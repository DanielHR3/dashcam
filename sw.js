importScripts('config.js');
const C = 'dashcam-6', A = ['./', 'index.html', 'app.css', 'overpass.woff2', 'config.js', 'app.js', 'consola.js', 'manifest.webmanifest', 'icon-180.png', 'icon-192.png', 'icon-512.png'];
const BLOQUE = 4 * 1024 * 1024;
self.addEventListener('install', e => e.waitUntil(caches.open(C).then(c => c.addAll(A)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x.startsWith('dashcam-') && x !== C).map(x => caches.delete(x)))).then(() => self.clients.claim())));

async function pedirToken() {
  for (const c of await self.clients.matchAll({ type: 'window' })) {
    const t = await new Promise(ok => { const m = new MessageChannel(); m.port1.onmessage = e => ok(e.data); c.postMessage('token', [m.port2]); setTimeout(ok, 1500); });
    if (t) return t;
  }
}
// El reproductor no puede mandar la credencial; aquí se agrega y se sirve el video por partes.
async function video(req, u) {
  const id = u.pathname.split('/').pop(), total = +u.searchParams.get('s'), t = await pedirToken();
  if (!t || !total || !/^[\w-]+$/.test(id)) return new Response('', { status: 401 });
  const m = (req.headers.get('range') || 'bytes=0-').match(/^bytes=(\d*)-(\d*)$/); if (!m) return new Response('', { status: 416 });
  const ini = m[1] ? +m[1] : Math.max(0, total - +m[2]);
  const fin = Math.min(m[1] && m[2] ? +m[2] : total - 1, ini + BLOQUE - 1, total - 1);
  if (ini > fin) return new Response('', { status: 416, headers: { 'Content-Range': `bytes */${total}` } });
  const r = await fetch(`${API_DRIVE}/files/${id}?alt=media`, { headers: { Authorization: 'Bearer ' + t, Range: `bytes=${ini}-${fin}` } });
  if (r.status !== 206) return new Response('', { status: r.ok ? 502 : r.status });
  return new Response(r.body, { status: 206, headers: { 'Content-Type': 'video/mp4', 'Accept-Ranges': 'bytes', 'Content-Range': `bytes ${ini}-${fin}/${total}`, 'Content-Length': fin - ini + 1 } });
}
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;
  if (u.pathname.startsWith(new URL('drive/', self.registration.scope).pathname)) return e.respondWith(video(e.request, u));
  e.respondWith(fetch(e.request).then(r => { if (r.ok) { const k = r.clone(); caches.open(C).then(c => c.put(e.request, k)); } return r; }).catch(() => caches.match(e.request, { ignoreSearch: true })));
});
