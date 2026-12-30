// Offline support for the installed app.
//
// tools/stage_web_dist.sh rewrites the next three lines when it stages a build. BUILD_ID becomes a
// hash of the build's files, this one included. SHELL lists the files of the build's own
// directory, b/<BUILD_ID>/, by their paths inside it: that directory holds the whole build and is
// never changed after its release. ENTRY lists the ones of them that the host also serves at the
// top of the site, where a browser asks for them: the document, the manifest and the icons.
//
// Each build is fetched whole, from its own directory only, into its own cache when its worker
// installs. The app is then served from that one cache, and the caches of other builds are dropped
// when the worker takes over. The document the worker answers with is the copy in the build's
// directory, so it names this build even if the host has moved on; and the document's files are
// asked for under b/<BUILD_ID>/, which only this build's worker answers. So the page, the scripts,
// the shader and the Wasm module always come from the same build, and a launch writes nothing.
// A request for a file of another build's directory is not answered here: it goes to the network.
//
// Served as committed (BUILD_ID 'dev', by tools/serve_webgpu.py), there is no build to pin: the
// worker caches nothing and every request goes to the network, so edits show on reload.
const BUILD_ID = 'dev';
const SHELL = [];
const ENTRY = [];

const CACHE_PREFIX = 'neovaldi-shell-';
const CACHE = CACHE_PREFIX + BUILD_ID;
const IS_STAGED = BUILD_ID !== 'dev';
const SCOPE_PATH = new URL('./', self.location).pathname;
const BUILD_DIR = `b/${BUILD_ID}/`;
const SHELL_PATHS = new Set(SHELL);
const ENTRY_PATHS = new Set(ENTRY);

// The file of this build a URL of this origin names, as its path inside the build's directory,
// whatever the query string; null when it names none.
function shellPath(url) {
  if (!url.pathname.startsWith(SCOPE_PATH)) return null;
  const path = url.pathname.slice(SCOPE_PATH.length) || 'index.html';
  if (ENTRY_PATHS.has(path)) return path;
  if (!path.startsWith(BUILD_DIR)) return null;
  const inBuild = path.slice(BUILD_DIR.length);
  return SHELL_PATHS.has(inBuild) ? inBuild : null;
}

// Where a shell file is fetched from: always the build's directory. The document is fetched as
// that directory itself: a host may redirect index.html to it, and a browser refuses a
// redirected response as the answer to a navigation.
function shellUrl(path) {
  return new URL(BUILD_DIR + (path === 'index.html' ? '' : path), self.location).href;
}

// The key a shell file is cached under.
function shellKey(path) {
  return new URL(BUILD_DIR + path, self.location).href;
}

// How many shell files are being fetched at a time. A fetch is not over until its body has been
// read, and a browser lets a worker have only so many unfinished ones while it installs (Chromium:
// three), so each file is stored, which reads it to its end, before the next one is asked for.
const PRECACHE_CONCURRENCY = 3;

// Fetches one shell file past the HTTP cache and stores it. Resolves once the whole body is in
// the cache.
async function precacheFile(cache, path) {
  let response = await fetch(shellUrl(path), { cache: 'no-store' });
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  if (response.redirected) {
    // A response that followed a redirect cannot answer a navigation; a copy of it can.
    response = new Response(await response.blob(), {
      status: response.status,
      statusText: response.statusText,
      headers: response.headers,
    });
  }
  await cache.put(shellKey(path), response);
}

// Stores every shell file or none: a failed install drops what it stored and leaves the previous
// build in charge. This build's cache is served only by this build's worker, which takes over
// only after this has succeeded.
async function precache() {
  const cache = await caches.open(CACHE);
  const pending = SHELL.slice();
  let failed = false;
  const worker = async () => {
    while (pending.length > 0 && !failed) {
      try {
        await precacheFile(cache, pending.shift());
      } catch (err) {
        failed = true;
        throw err;
      }
    }
  };
  try {
    await Promise.all(Array.from({ length: PRECACHE_CONCURRENCY }, worker));
  } catch (err) {
    await caches.delete(CACHE);
    throw err;
  }
}

self.addEventListener('install', (event) => {
  if (!IS_STAGED) {
    event.waitUntil(self.skipWaiting());
    return;
  }
  event.waitUntil(precache().then(() => self.skipWaiting()));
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

// A notification of a page (page_notifications.mjs) was touched, or put away by the user: its page is told, and comes to the
// front if it was touched, but for a button that is to be quiet. Where the page is gone, the app is opened anew: only a page does
// what a button is for.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(tellPages(event, 'opened'));
});
self.addEventListener('notificationclose', (event) => event.waitUntil(tellPages(event, 'dismissed')));
async function tellPages({ notification, action }, what) {
  const pages = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  // Only the page that the notification is of answers.
  const own = pages.map((page) => new Promise((found) => {
    const { port1, port2 } = new MessageChannel();
    port1.onmessage = () => {
      port1.close();
      found(page);
    };
    page.postMessage({ what, action, notification: notification.data }, [port2]);
  }));
  if (what !== 'opened') return;
  const page = await Promise.race([...own, new Promise((none) => { setTimeout(none, 500); })]);
  if (page) {
    if (!notification.data?.quiet?.includes(action)) await page.focus();
  } else await self.clients.openWindow('./');
}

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
        .then((cache) => cache.match(shellKey(path)))
        // Only missing if the browser evicted the cache. The network then stands in, with the
        // same file of the same build; if the host no longer has it, the page says it failed.
        .then((cached) => cached || fetch(path === 'index.html' ? request : shellUrl(path))),
    );
  });
}
