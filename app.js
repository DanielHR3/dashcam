const $ = s => document.querySelector(s);
const nodo = (t, txt, cl) => { const e = document.createElement(t); if (txt != null) e.textContent = txt; if (cl) e.className = cl; return e; };
const guardar = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
const leer = k => { try { return localStorage.getItem(k); } catch { return null; } };

function pintar(e) {
  const fecha = new Date(e.ultimo_respaldo);
  if (e.version !== 1 || isNaN(fecha) || typeof e.dias !== 'object') throw new Error('formato');
  const cortes = e.cortes || {}, dias = [...new Set([...Object.keys(e.dias), ...Object.keys(cortes)])].sort().reverse().slice(0, 14);
  const peor = dias.length ? (cortes[dias[0]] || 0) : 0, malo = peor > 10;
  $('#resumen').textContent = 'Último respaldo: ' + fecha.toLocaleString('es-MX', { dateStyle: 'medium', timeStyle: 'short' });
  const caja = $('#estado'); caja.replaceChildren(nodo('p', malo ? `El último día tuvo ${peor} cortes. Revisa cable y cargador.` : 'El último día no muestra cortes fuera de lo normal.', malo ? 'mal' : 'bien'));
  const fallas = e.ultima_corrida?.fallas; if (fallas) caja.append(nodo('p', `${fallas} videos no se pudieron copiar. Se reintentan en el próximo respaldo.`, 'mal'));
  const t = nodo('table'), h = nodo('tr'); ['Día', 'Clips', 'Minutos', 'Cortes'].forEach(x => { const c = nodo('th', x); c.scope = 'col'; h.append(c); }); t.append(h);
  for (const d of dias) { const f = nodo('tr'), x = e.dias[d] || {}; [d, x.clips || 0, Math.round(x.minutos || 0)].forEach(y => f.append(nodo('td', y))); const c = cortes[d] || 0; f.append(nodo('td', c, c > 10 ? 'mal' : '')); t.append(f); }
  caja.append(t);
}
$('#fEstado').onchange = async ev => {
  const f = ev.target.files[0]; if (!f) return;
  try { const e = JSON.parse(await f.text()); pintar(e); const { hechos, ...corto } = e; guardar('estado', JSON.stringify(corto)); }
  catch { $('#estado').replaceChildren(nodo('p', 'Ese archivo no es el estado.json de la dashcam.', 'mal')); }
  ev.target.value = '';
};
let url;
$('#fVideo').onchange = ev => {
  const f = ev.target.files[0]; if (!f) return;
  if (url) URL.revokeObjectURL(url); url = URL.createObjectURL(f);
  $('#v').src = url; $('#v').hidden = false; $('#vNombre').textContent = f.name;
};
$('#v').onerror = () => { $('#vNombre').textContent = 'No se pudo abrir ese video. Usa los MP4 de la carpeta Dashcam.'; };
const cajas = [...document.querySelectorAll('#checks input')], marcas = (leer('checks') || '').split('');
cajas.forEach((c, i) => { c.checked = marcas[i] === '1'; c.onchange = () => guardar('checks', cajas.map(x => +x.checked).join('')); });
const previo = leer('estado'); if (previo) try { pintar(JSON.parse(previo)); } catch {}
if (matchMedia('(display-mode: standalone)').matches || navigator.standalone) $('#instalar').hidden = true;
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js');
