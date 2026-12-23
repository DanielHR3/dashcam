const $ = s => document.querySelector(s);
const nodo = (t, txt, cl) => { const e = document.createElement(t); if (txt != null) e.textContent = txt; if (cl) e.className = cl; return e; };
const guardar = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
const leer = k => { try { return localStorage.getItem(k); } catch { return null; } };

const diaLargo = d => /^\d{4}-/.test(d) ? new Date(d + 'T12:00').toLocaleDateString('es-MX', { weekday: 'short', day: 'numeric', month: 'short' }).replace(/^./, x => x.toUpperCase()) : d;

function pintar(e) {
  const fecha = new Date(e.ultimo_respaldo);
  if (e.version !== 1 || isNaN(fecha) || typeof e.dias !== 'object') throw new Error('formato');
  const cortes = e.cortes || {}, dias = [...new Set([...Object.keys(e.dias), ...Object.keys(cortes)])].sort().reverse().slice(0, 14);
  const peor = dias.length ? (cortes[dias[0]] || 0) : 0, malo = peor > 10;
  $('#resumen').textContent = 'Respaldo: ' + fecha.toLocaleString('es-MX', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' });
  const caja = $('#estado'); caja.replaceChildren(nodo('p', malo ? `${diaLargo(dias[0])} tuvo ${peor} cortes. Revisa cable y cargador.` : 'Sin cortes fuera de lo normal en el último día respaldado.', 'veredicto' + (malo ? ' mal' : '')));
  const fallas = e.ultima_corrida?.fallas; if (fallas) caja.append(nodo('p', `${fallas} videos no se pudieron copiar. Se intentará de nuevo en el próximo respaldo.`, 'mal'));
  const l = nodo('ul', null, 'dias'), tope = Math.max(1, ...dias.map(d => e.dias[d]?.minutos || 0));
  for (const d of dias) {
    const x = e.dias[d] || {}, c = cortes[d] || 0, m = Math.round(x.minutos || 0), li = nodo('li'), f = nodo('div'), g = nodo('div'), p = nodo('progress');
    f.append(nodo('b', diaLargo(d)), nodo('span', x.minutos && m < 1 ? 'menos de 1 min' : `${m} min`));
    g.append(nodo('span', `${x.clips || 0} videos`), nodo('span', c === 1 ? '1 corte' : `${c} cortes`, c > 10 ? 'mal' : ''));
    p.max = tope; p.value = x.minutos || 0; p.setAttribute('aria-label', 'Minutos guardados'); li.append(f, g, p); l.append(li);
  }
  caja.append(l);
}
function abrirReporte(texto) {
  try { const e = JSON.parse(texto); pintar(e); const { hechos, ...corto } = e; guardar('estado', JSON.stringify(corto)); return true; }
  catch { $('#estado').replaceChildren(nodo('p', 'Ese archivo no es el reporte. Busca estado.json en la carpeta Dashcam.', 'mal')); return false; }
}
$('#fEstado').onchange = async ev => {
  const f = ev.target.files[0]; if (!f) return;
  abrirReporte(await f.text());
  ev.target.value = '';
};
const cajas = [...document.querySelectorAll('#checks input')], marcas = (leer('checks') || '').split('');
cajas.forEach((c, i) => { c.checked = marcas[i] === '1'; c.onchange = () => guardar('checks', cajas.map(x => +x.checked).join('')); });
const previo = leer('estado'); if (previo) try { pintar(JSON.parse(previo)); } catch {}
if (matchMedia('(display-mode: standalone)').matches || navigator.standalone) $('#instalar').hidden = true;
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js');
const botones = [...document.querySelectorAll('nav button')];
botones.forEach(b => b.onclick = () => {
  botones.forEach(x => { if (x === b) x.setAttribute('aria-current', 'page'); else x.removeAttribute('aria-current'); $('#' + x.dataset.vista).hidden = x !== b; });
  if (b.dataset.vista !== 'vVideos') $('#v').pause(); scrollTo(0, 0);
});
