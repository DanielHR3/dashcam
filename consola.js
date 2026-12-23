// Consola de videos: Drive (solo lectura) o archivos elegidos a mano.
const NOMBRES = { A: 'Principal', B: 'Secundaria' };
let clips = [], actual = null, token = null;

function leerNombre(n) {
  const m = n.match(/^(\d{4}-\d\d-\d\d)_(\d\d)-(\d\d)-(\d\d)_([AB])_/);
  return m ? { dia: m[1], hora: `${m[2]}:${m[3]}:${m[4]}`, serie: m[5] } : { dia: 'Sin fecha', hora: '', serie: '' };
}
const titulo = c => c.hora ? `${c.dia} ${c.hora}, ${NOMBRES[c.serie]}` : c.nombre;
const aviso = t => { $('#vNombre').textContent = t; };
const visibles = () => clips.filter(c => c.dia === $('#dia').value && (!$('#serie').value || c.serie === $('#serie').value));

function cargar(nuevos) {
  clips.forEach(c => c.local && URL.revokeObjectURL(c.src));
  clips = nuevos.sort((a, b) => (b.dia + b.hora + b.nombre).localeCompare(a.dia + a.hora + a.nombre));
  actual = null; $('#v').hidden = $('#mandos').hidden = true; $('#v').removeAttribute('src');
  $('#dia').replaceChildren(...[...new Set(clips.map(c => c.dia))].map(d => new Option(d, d)));
  $('#serie').value = ''; $('#filtros').hidden = !clips.length;
  aviso(clips.length ? `${clips.length} videos` : 'No hay videos en la carpeta Dashcam.'); listar();
}
function listar() {
  $('#lista').replaceChildren(...visibles().map(c => {
    const li = nodo('li'), b = nodo('button'); b.type = 'button';
    b.append(nodo('span', c.hora || c.nombre), nodo('span', NOMBRES[c.serie] || ''));
    if (c === actual) b.setAttribute('aria-current', 'true');
    b.onclick = () => ver(c); li.append(b); return li;
  }));
}
const pareja = c => c.hora ? clips.find(x => x.dia === c.dia && x.hora === c.hora && x.serie !== c.serie) : null;
// La lista va del más nuevo al más viejo; "siguiente" avanza en el tiempo y conserva la cámara.
const vecino = paso => { const l = clips.filter(c => c.serie === actual.serie); return l[l.indexOf(actual) - paso]; };
function ver(c, seg = 0) {
  actual = c; const v = $('#v'); v.hidden = $('#mandos').hidden = false; v.src = c.src;
  if (seg) v.addEventListener('loadedmetadata', () => { v.currentTime = Math.min(seg, v.duration || seg); }, { once: true });
  v.play().catch(() => {}); aviso(titulo(c));
  $('#otra').disabled = !pareja(c); $('#sig').disabled = !vecino(1); $('#ant').disabled = !vecino(-1);
  if (c.dia !== $('#dia').value) $('#dia').value = c.dia;
  listar(); v.scrollIntoView({ block: 'nearest' });
}
$('#dia').onchange = $('#serie').onchange = listar;
$('#sig').onclick = () => ver(vecino(1)); $('#ant').onclick = () => ver(vecino(-1));
$('#otra').onclick = () => ver(pareja(actual), $('#v').currentTime);
$('#v').onended = () => { const s = vecino(1); if (s) ver(s); };
$('#v').onerror = () => { if (actual) aviso(actual.local ? 'No se pudo abrir ese video. Usa los MP4 de la carpeta Dashcam.' : 'No se pudo abrir. Si pasó una hora, vuelve a conectar tu Drive.'); };
$('#fVideo').onchange = ev => {
  const f = [...ev.target.files]; if (!f.length) return;
  cargar(f.map(x => ({ nombre: x.name, src: URL.createObjectURL(x), local: true, ...leerNombre(x.name) })));
  ver(clips[0]); ev.target.value = '';
};

// --- Google Drive ---
const sesion = (k, v) => { try { return v === undefined ? sessionStorage.getItem(k) : v === null ? sessionStorage.removeItem(k) : sessionStorage.setItem(k, v); } catch { return null; } };
const inicio = location.origin + location.pathname.replace(/index\.html$/, '');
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
    if (x.status === 401) { token = null; sesion('token', null); $('#conectar').hidden = false; throw new Error('La sesión de Drive terminó. Vuelve a conectar.'); }
    if (!x.ok) throw new Error(`Drive respondió ${x.status}. Intenta otra vez.`);
    const j = await x.json(); r = r.concat(j.files); pagina = j.nextPageToken;
  } while (pagina);
  return r;
}
async function abrirDrive() {
  $('#conectar').hidden = true; aviso('Buscando videos en tu Drive…');
  try {
    const CARPETA = "mimeType='application/vnd.google-apps.folder' and trashed=false";
    const raiz = await pedir(`name='Dashcam' and 'root' in parents and ${CARPETA}`, 'id');
    if (!raiz.length) return cargar([]);
    const dias = await pedir(`'${raiz[0].id}' in parents and ${CARPETA}`, 'id'); let f = [];
    for (let i = 0; i < dias.length; i += 20)
      f = f.concat(await pedir(`(${dias.slice(i, i + 20).map(d => `'${d.id}' in parents`).join(' or ')}) and trashed=false and mimeType contains 'video/'`, 'id,name,size'));
    await navigator.serviceWorker.ready;
    cargar(f.map(x => ({ nombre: x.name, src: `drive/${x.id}?s=${x.size}`, ...leerNombre(x.name) })));
  } catch (e) { aviso(e.message); $('#conectar').hidden = false; }
}
navigator.serviceWorker?.addEventListener('message', e => { if (e.data === 'token') e.ports[0].postMessage(token); });
$('#conectar').onclick = entrar;
const vuelta = new URLSearchParams(location.hash.slice(1));
if (vuelta.has('state')) {
  history.replaceState(null, '', inicio);
  if (vuelta.get('state') === sesion('estadoOAuth') && vuelta.get('access_token')) sesion('token', vuelta.get('access_token'));
  else aviso('No se conectó tu Drive.');
  sesion('estadoOAuth', null);
}
if (CLIENTE_GOOGLE) { token = sesion('token'); if (token) abrirDrive(); else $('#conectar').hidden = false; }
