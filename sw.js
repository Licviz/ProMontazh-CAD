/* ПРОмонтаж iOS / iPadOS & Desktop Offline Service Worker v5.3.0 (seq 138) */
const CACHE_NAME = 'promontazh-pwa-v5.3.0-138';
const CORE_ASSETS = [
  './',
  './index.html',
  './styles.css',
  './catalogs.js',
  './calculator.js',
  './cad_engine.js',
  './pdf_export.js',
  './dxf_export.js',
  './manifest.webmanifest',
  './apple-touch-icon.png',
  './icon-192.png',
  './icon-512.png',
  './favicon.ico'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(CORE_ASSETS)).catch(() => null)
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.map((k) => (k !== CACHE_NAME && k.startsWith('promontazh-pwa-')) ? caches.delete(k) : Promise.resolve()))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (!req || req.method !== 'GET') return;
  let url;
  try { url = new URL(req.url); } catch (e) { return; }
  if (url.origin !== self.location.origin) return;
  const p = url.pathname || '';
  if (
    p.includes('/api/') ||
    p.endsWith('/health') ||
    p.endsWith('/status') ||
    p.endsWith('/pay') ||
    p.endsWith('/dashboard') ||
    p.includes('/file/')
  ) {
    return;
  }

  event.respondWith(
    fetch(req)
      .then((netResp) => {
        if (netResp && netResp.status === 200 && (netResp.type === 'basic' || netResp.type === 'cors')) {
          const clone = netResp.clone();
          caches.open(CACHE_NAME).then((c) => c.put(req, clone)).catch(() => null);
        }
        return netResp;
      })
      .catch(() =>
        caches.match(req, { ignoreSearch: true }).then((cached) => {
          if (cached) return cached;
          if (req.mode === 'navigate') return caches.match('./index.html', { ignoreSearch: true });
          return Response.error();
        })
      )
  );
});
