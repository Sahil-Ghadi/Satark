const CACHE_NAME = 'phishguard-bharat-v1';
const SHELL_ASSETS = ['/', '/app', '/manifest.json', '/icon.svg'];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(SHELL_ASSETS)).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  // Never cache live API analysis or family acknowledgment calls
  if (url.pathname.startsWith('/v1/') || event.request.method !== 'GET') {
    return;
  }
  // For shared Android intents (/app?text=...), serve the cached /app shell if offline
  if (url.pathname === '/app' || url.pathname === '/') {
    event.respondWith(
      fetch(event.request).catch(() => caches.match('/app'))
    );
    return;
  }
  event.respondWith(
    caches.match(event.request).then((cached) => cached || fetch(event.request))
  );
});
