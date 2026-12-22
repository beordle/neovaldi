// Offline support for the installed app. Every request goes to the network first, so a deploy is
// picked up on the next launch; the cache is only read when the network is unavailable.
const CACHE = 'neovaldi-shell-v10';

const SHELL = [
  './',
  './manifest.webmanifest',
  './rhi_webgpu.mjs',
  './valdi_glass.wgsl',
  './wasm/neovaldi_wasm_bin.js',
  './wasm/neovaldi_wasm_bin.wasm',
  './fonts/Roboto-Regular.ttf',
  './fonts/NotoSansSC-UI.otf',
  './fonts/NotoSymbols.ttf',
  './icons/icon-192.png',
  './icons/icon-512.png',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) => cache.addAll(SHELL))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((names) => Promise.all(names.filter((name) => name !== CACHE).map((name) => caches.delete(name))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET' || new URL(request.url).origin !== self.location.origin) {
    return;
  }
  event.respondWith(
    fetch(request)
      .then((response) => {
        if (response.ok) {
          const copy = response.clone();
          caches.open(CACHE).then((cache) => cache.put(request, copy));
        }
        return response;
      })
      .catch(() =>
        caches.match(request, { ignoreSearch: true }).then((cached) => cached || Response.error()),
      ),
  );
});
