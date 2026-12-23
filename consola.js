// Consola de videos: Drive (solo lectura) o archivos elegidos a mano.
const NOMBRES = { A: 'Principal', B: 'Secundaria' };
let clips = [], actual = null, token = null, cam = 'A';

function leerNombre(n) {
  const m = n.match(/^(\d{4}-\d\d-\d\d)_(\d\d)-(\d\d)-(\d\d)_([AB])_/);
  return m ? { dia: m[1], hora: `${m[2]}:${m[3]}:${m[4]}`, serie: m[5] } : { dia: 'Sin fecha', hora: '', serie: '' };
}
const aviso = t => { $('#vNombre').textContent = t; };
const momento = c => c.dia + ' ' + (c.hora || c.nombre);
const segs = h => h.split(':').reduce((t, x) => t * 60 + +x, 0);
const tomas = c => clips.filter(x => momento(x) === momento(c));
// Un momento puede tener dos tomas; se muestra la de la cámara elegida, o la que haya.
function momentos() {
  const m = new Map();
  for (const c of clips) { const k = momento(c); if (!m.has(k) || c.serie === cam) m.set(k, c); }
  return [...m.values()];
}
const delDia = () => momentos().filter(c => c.dia === $('#dia').value);

function cargar(nuevos) {
  clips.forEach(c => c.local && URL.revokeObjectURL(c.src));
  clips = nuevos.sort((a, b) => momento(a).localeCompare(momento(b)));
  actual = null; $('#v').removeAttribute('src'); $('#reproductor').hidden = $('#mandos').hidden = true;
  $('#escena').classList.remove('chica');
  $('#dia').replaceChildren(...[...new Set(clips.map(c => c.dia))].reverse().map(d => new Option(diaLargo(d), d)));
  $('#jornada').hidden = !clips.length; $('#comoElegir').hidden = !!clips.length;
  $('#elegir span').textContent = clips.length ? 'Elegir otros videos' : 'Elegir videos';
  if (clips.length) { const l = delDia(); ver(l[l.length - 1], 0, false); } else aviso('No hay videos en la carpeta Dashcam.');
}
function listar() {
  const l = delDia(), con = l.filter(c => c.hora);
  $('#cuantos').textContent = l.length === 1 ? '1 grabación' : `${l.length} grabaciones`;
  $('#camino').hidden = $('#horas').hidden = !con.length;
  if (con.length) {
    const ini = Math.floor(segs(con[0].hora) / 3600), fin = Math.floor(segs(con[con.length - 1].hora) / 3600) + 1, tramo = (fin - ini) * 3600;
    $('#rayas').replaceChildren(...con.map(c => {
      const i = nodo('i'); i.style.left = (segs(c.hora) - ini * 3600) / tramo * 100 + '%'; i.style.width = 180 / tramo * 100 + '%';
      if (actual && momento(c) === momento(actual)) i.className = 'aqui'; return i;
    }));
    $('#horas').replaceChildren(...(fin - ini > 1 ? [ini, Math.round((ini + fin) / 2), fin] : [ini, fin]).map(h => nodo('span', `${h}:00`)));
    $('#camino').onclick = ev => {
      const r = $('#rayas').getBoundingClientRect(), t = ini * 3600 + (ev.clientX - r.left) / r.width * tramo;
      ver(con.reduce((a, b) => Math.abs(segs(b.hora) - t) < Math.abs(segs(a.hora) - t) ? b : a));
    };
  }
  $('#lista').replaceChildren(...l.map(c => {
    const li = nodo('li'), b = nodo('button'), n = tomas(c).length; b.type = 'button';
    b.append(nodo('span', c.hora ? c.hora.slice(0, 5) : c.nombre), nodo('span', n > 1 ? '2 cámaras' : NOMBRES[c.serie] || ''));
    if (actual && momento(c) === momento(actual)) b.setAttribute('aria-current', 'true');
    b.onclick = () => ver(c); li.append(b); return li;
  }));
}
const vecino = paso => { const l = momentos(); return l[l.findIndex(c => momento(c) === momento(actual)) + paso]; };
function ver(c, seg = 0, tocar = true) {
  actual = c; const v = $('#v'), t = tomas(c); $('#reproductor').hidden = $('#mandos').hidden = false; $('#escena').classList.add('chica');
  v.src = c.src;
  if (seg) v.addEventListener('loadedmetadata', () => { v.currentTime = Math.min(seg, v.duration || seg); }, { once: true });
  if (tocar) v.play().catch(() => {});
  aviso(c.hora ? `${diaLargo(c.dia)}, ${c.hora}` : c.nombre);
  document.querySelectorAll('[data-cam]').forEach(b => { b.disabled = !t.some(x => x.serie === b.dataset.cam); b.setAttribute('aria-pressed', c.serie === b.dataset.cam); });
  $('#sig').disabled = !vecino(1); $('#ant').disabled = !vecino(-1);
  $('#dia').value = c.dia; listar();
  const li = $('#lista [aria-current]'), caja = $('#lista'); if (li) caja.scrollTop = li.offsetTop - caja.offsetTop - 60;
}
$('#dia').onchange = () => ver(delDia()[0], 0, false);
$('#sig').onclick = () => ver(vecino(1)); $('#ant').onclick = () => ver(vecino(-1));
document.querySelectorAll('[data-cam]').forEach(b => b.onclick = () => { cam = b.dataset.cam; if (actual.serie !== cam) ver(tomas(actual).find(x => x.serie === cam), $('#v').currentTime); });
$('#v').onended = () => { const s = vecino(1); if (s) ver(s); };
$('#v').onerror = () => { if (actual) aviso(actual.local ? 'No se pudo abrir ese video. Usa los MP4 de la carpeta Dashcam.' : 'No se pudo abrir. Si pasó una hora, vuelve a conectar tu Drive.'); };
$('#fVideo').onchange = async ev => {
  const f = [...ev.target.files], rep = f.find(x => x.name.endsWith('.json')), vid = f.filter(x => !x.name.endsWith('.json'));
  if (rep) { const ok = abrirReporte(await rep.text()); if (!vid.length) aviso(ok ? 'Reporte abierto. Míralo en Respaldo.' : 'Ese archivo no es un video ni el reporte.'); }
  if (vid.length) cargar(vid.map(x => ({ nombre: x.name, src: URL.createObjectURL(x), local: true, ...leerNombre(x.name) })));
  ev.target.value = '';
};

// --- Google Drive ---
const sesion = (k, v) => { try { return v === undefined ? sessionStorage.getItem(k) : v === null ? sessionStorage.removeItem(k) : sessionStorage.setItem(k, v); } catch { return null; } };
const inicio = location.origin + location.pathname.replace(/index\.html$/, '');
const conexion = si => { $('#conectar').hidden = $('#permiso').hidden = !si; };
function entrar() {
  const estado = crypto.randomUUID(); sesion('estadoOAuth', estado);
  location.href = 'https://accounts.google.com/o/oauth2/v2/auth?' + new URLSearchParams({
    client_id: CLIENTE_GOOGLE, redirect_uri: inicio, response_type: 'token', state: estado,
    scope: 'https://www.googleapis.com/auth/drive.readonly' });
}
async function pedir(q, campos) {
  let r = [], pagina = '';
  do {
    const p = new URLSearchParams({ q, fields: `nextPageToken,files(${campos})`, pageSize: 1000 }); if (pagina) p.set('pageToken', pagina);
    const x = await fetch(`${API_DRIVE}/files?${p}`, { headers: { Authorization: 'Bearer ' + token } });
    if (x.status === 401) { token = null; conexion(true); throw new Error('La sesión de Drive terminó. Vuelve a conectar.'); }
    if (!x.ok) throw new Error(`Drive respondió ${x.status}. Intenta otra vez.`);
    const j = await x.json(); r = r.concat(j.files); pagina = j.nextPageToken;
  } while (pagina);
  return r;
}
async function abrirDrive() {
  conexion(false); aviso('Buscando videos en tu Drive…');
  try {
    const CARPETA = "mimeType='application/vnd.google-apps.folder' and trashed=false";
    const raiz = await pedir(`name='Dashcam' and 'root' in parents and ${CARPETA}`, 'id');
    if (!raiz.length) return cargar([]);
    const rep = await pedir(`name='estado.json' and '${raiz[0].id}' in parents and trashed=false`, 'id');
    if (rep.length) { const x = await fetch(`${API_DRIVE}/files/${rep[0].id}?alt=media`, { headers: { Authorization: 'Bearer ' + token } }); if (x.ok) abrirReporte(await x.text()); }
    const dias = await pedir(`'${raiz[0].id}' in parents and ${CARPETA}`, 'id'); let f = [];
    for (let i = 0; i < dias.length; i += 20)
      f = f.concat(await pedir(`(${dias.slice(i, i + 20).map(d => `'${d.id}' in parents`).join(' or ')}) and trashed=false and mimeType contains 'video/'`, 'id,name,size'));
    await navigator.serviceWorker.ready;
    cargar(f.map(x => ({ nombre: x.name, src: `drive/${x.id}?s=${x.size}`, ...leerNombre(x.name) })));
  } catch (e) { aviso(e.message); conexion(true); }
}
navigator.serviceWorker?.addEventListener('message', e => { if (e.data === 'token') e.ports[0].postMessage(token); });
$('#conectar').onclick = entrar;
const vuelta = new URLSearchParams(location.hash.slice(1));
if (vuelta.has('state')) {
  history.replaceState(null, '', inicio);
  if (vuelta.get('state') === sesion('estadoOAuth') && vuelta.get('access_token')) token = vuelta.get('access_token'); // solo en memoria: el origen se comparte con otras páginas
  else aviso('No se conectó tu Drive.');
  sesion('estadoOAuth', null);
}
if (CLIENTE_GOOGLE) { if (token) abrirDrive(); else conexion(true); }
