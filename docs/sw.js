// Offline copy of the app: the network first (so updates arrive), the copy when there is no network.
const CACHE = 'titan-v2';
const FILES = ['./', 'index.html', 'style.css', 'app.js', 'data.js', 'manifest.webmanifest',
  'icons/icon-180.png', 'icons/icon-192.png', 'icons/icon-512.png'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const cached = await cache.match(e.request, { ignoreSearch: true });
    const network = fetch(e.request).then(r => {
      if (r.ok) cache.put(e.request, r.clone());
      return r;
    });
    if (!cached) return network;
    // Weak network in the gym: don't wait more than 3 seconds.
    const timeout = new Promise(res => setTimeout(() => res(cached), 3000));
    return Promise.race([network.then(r => (r.ok ? r : cached)).catch(() => cached), timeout]);
  })());
});
