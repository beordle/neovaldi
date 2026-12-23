// Offline support for the installed app.
//
// tools/stage_web_dist.sh rewrites the next two lines when it stages a build: BUILD_ID becomes a
// hash of the staged files and SHELL the list of them. Each build is fetched whole into its own
// cache when its worker installs, the app is then served from that one cache only, and the caches
// of other builds are dropped when the worker takes over. So the page, the script, the shader and
// the wasm module always come from the same build, and a launch writes nothing.
//
// Served as committed (BUILD_ID 'dev', by tools/serve_webgpu.py), there is no build to pin: the
// worker caches nothing and every request goes to the network, so edits show on reload.
const BUILD_ID = 'dev';
const SHELL = [];

const CACHE_PREFIX = 'neovaldi-shell-';
const CACHE = CACHE_PREFIX + BUILD_ID;
const IS_STAGED = BUILD_ID !== 'dev';
const SCOPE_PATH = new URL('./', self.location).pathname;
const SHELL_PATHS = new Set(SHELL);

// The shell file a URL of this origin names, whatever its query string; null when it names none.
function shellPath(url) {
  if (!url.pathname.startsWith(SCOPE_PATH)) return null;
  const path = url.pathname.slice(SCOPE_PATH.length) || 'index.html';
  return SHELL_PATHS.has(path) ? path : null;
}

self.addEventListener('install', (event) => {
  if (!IS_STAGED) {
    event.waitUntil(self.skipWaiting());
    return;
  }
  event.waitUntil(
    caches
      .open(CACHE)
      // Past the HTTP cache, so every file is the one this build was deployed with. addAll
      // stores all of them or none; a failed install leaves the previous build in charge.
      .then((cache) => cache.addAll(SHELL.map((path) => new Request(path, { cache: 'no-store' }))))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((names) =>
        Promise.all(
          names
            .filter((name) => name.startsWith(CACHE_PREFIX) && (!IS_STAGED || name !== CACHE))
            .map((name) => caches.delete(name)),
        ),
      )
      .then(() => self.clients.claim()),
  );
});

if (IS_STAGED) {
  self.addEventListener('fetch', (event) => {
    const request = event.request;
    if (request.method !== 'GET') return;
    const url = new URL(request.url);
    if (url.origin !== self.location.origin) return;
    const path = shellPath(url);
    if (path === null) return;
    event.respondWith(
      caches
        .open(CACHE)
        .then((cache) => cache.match(new URL(path, self.location).href))
        // Only missing if the browser evicted the cache; the network then stands in.
        .then((cached) => cached || fetch(request)),
    );
  });
}
