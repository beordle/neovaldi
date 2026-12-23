#!/usr/bin/env node
// Checks that a release never leaves a page running files of two builds.
//
//   node tools/release_switch_check.mjs <siteA> <siteB> [--only <text>]
//
// <siteA> and <siteB> are two directories staged by tools/stage_web_dist.sh from different
// sources (its second argument), A the build that is live and B the one released over it.
// --only runs the scenarios whose name contains the text.
//
// The check is its own host: it serves one of the two directories at a time, as a host that keeps
// one release does, with the cache lifetimes of that directory's _headers file, and replaces A
// by B at a chosen request. Every response a page receives is traced to its build, by the
// build directory in its path and by its bytes. In Chromium through Playwright it requires:
//
//   alone      each build, served alone, runs, and only on its own files
//   switch     A is replaced by B just before the page asks for a given file, at several points
//              of the load (after the document, inside the module graph, between the Wasm
//              module's script and the module itself, before the shader, before the fonts),
//              without and with a service worker: the page ends up running, on files of one
//              build only, with no help
//   revisit    a browser that has loaded A comes back after B was released: the same
//   failure    the answer to a request of the load is cut off half way: the page does not stay on its loading line, it
//              says that it failed and offers a reload, and the reload runs
//   update     a service worker installed from A, after B is released: the page moves to B by
//              itself, B's worker answers every request from a cache that holds exactly B's
//              files, A's cache is gone, and the app starts offline
//   install    A is replaced by B while A's worker is still fetching its files: whatever
//              cache is left holds one whole build, and the page still runs on one build
//
// <siteA> may be a build staged before builds had directories of their own (no b/, one set of
// fixed names): that is the one release that changes scheme. Its page cannot recover by
// itself, so where it ends up not running, the check requires that it loaded nothing of B, and
// that a reload then runs B.
//
// Exits 0 when all of it holds, 1 otherwise, 2 on a usage error or when --only matches nothing.
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');

const CHROMIUM_ARGS = [
  '--enable-unsafe-webgpu',
  '--enable-features=Vulkan,WebGPU',
  '--use-vulkan=swiftshader',
  '--use-angle=swiftshader',
  '--ignore-gpu-blocklist',
];
const CACHE_PREFIX = 'neovaldi-shell-';
// How long a page may stay on its loading line before that counts as hanging.
const BOOT_TIMEOUT_MS = Number(process.env.RELEASE_CHECK_BOOT_TIMEOUT_MS ?? 60000);
const WORKER_TIMEOUT_MS = Number(process.env.RELEASE_CHECK_WORKER_TIMEOUT_MS ?? 120000);
// The files whose request a switch or a cut-off is hung on: the name each ends with.
const SWITCH_POINTS = ['main.mjs', 'page_engine.mjs', 'neovaldi_wasm_bin.js', 'neovaldi_wasm_bin.wasm', 'valdi_glass.wgsl', 'Roboto-Regular.ttf'];
const CUT_POINTS = ['page_engine.mjs', 'neovaldi_wasm_bin.wasm', 'valdi_glass.wgsl', 'Roboto-Regular.ttf'];
const MIME = {
  '.html': 'text/html; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.wasm': 'application/wasm',
  '.wgsl': 'text/plain; charset=utf-8', '.json': 'application/json', '.webmanifest': 'application/manifest+json',
  '.png': 'image/png', '.svg': 'image/svg+xml', '.ttf': 'font/ttf', '.otf': 'font/otf',
};

const args = process.argv.slice(2);
const onlyIndex = args.indexOf('--only');
const only = onlyIndex >= 0 ? args.splice(onlyIndex, 2)[1] : undefined;
if (args.length !== 2 || (onlyIndex >= 0 && !only)) {
  console.error('usage: release_switch_check.mjs <siteA> <siteB> [--only <text>]');
  process.exit(2);
}

const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');

/** A staged directory: its build id (null if staged before builds had directories), its files and their hashes. */
function readSite(label, dir) {
  const root = path.resolve(dir);
  const files = new Map();
  const walk = (rel) => {
    for (const entry of fs.readdirSync(path.join(root, rel), { withFileTypes: true })) {
      const child = rel ? `${rel}/${entry.name}` : entry.name;
      if (entry.isDirectory()) walk(child);
      else files.set(child, sha(fs.readFileSync(path.join(root, child))));
    }
  };
  walk('');
  if (!files.has('index.html') || !files.has('sw.js')) {
    console.error(`release_switch_check: ${dir} is not a staged site (no index.html or sw.js)`);
    process.exit(2);
  }
  const worker = fs.readFileSync(path.join(root, 'sw.js'), 'utf8');
  const workerBuild = /^const BUILD_ID = '([^']*)';$/m.exec(worker)?.[1];
  const pageBuild = /<meta name="neovaldi-build" content="([^"]*)"/.exec(fs.readFileSync(path.join(root, 'index.html'), 'utf8'))?.[1];
  if (!workerBuild || workerBuild === 'dev' || pageBuild === 'dev') {
    console.error(`release_switch_check: ${dir} is not staged (tools/stage_web_dist.sh)`);
    process.exit(2);
  }
  // Cache lifetimes as the host would send them: the directory's _headers, else a static host's default.
  const rules = [];
  if (files.has('_headers')) {
    let rule = null;
    for (const line of fs.readFileSync(path.join(root, '_headers'), 'utf8').split('\n')) {
      if (/^\S/.test(line)) rules.push(rule = { pattern: line.trim(), headers: {} });
      else if (rule && line.includes(':')) rule.headers[line.slice(0, line.indexOf(':')).trim()] = line.slice(line.indexOf(':') + 1).trim();
    }
  }
  const headersFor = (pathname) => {
    const headers = { 'Cache-Control': 'public, max-age=0, must-revalidate' };
    for (const rule of rules) {
      const matches = rule.pattern.endsWith('*') ? pathname.startsWith(rule.pattern.slice(0, -1)) : pathname === rule.pattern;
      if (matches) Object.assign(headers, rule.headers);
    }
    return headers;
  };
  return { label, root, files, hashes: new Set(files.values()), workerBuild, dir: pageBuild ? `/b/${pageBuild}/` : null, headersFor };
}

const sites = { A: readSite('A', args[0]), B: readSite('B', args[1]) };
if (sites.A.workerBuild === sites.B.workerBuild) {
  console.error(`release_switch_check: both directories hold build ${sites.A.workerBuild}; stage two different ones`);
  process.exit(2);
}
if (sites.B.dir === null) {
  console.log('note: <siteB> was staged before builds had directories of their own; this is a run against that scheme');
}
const oldPage = sites.A.dir === null;

// The host. `live` is the release it serves; `onRequest(pathname, headers)` is asked before each
// request is answered and may change `live`, or return 'cut' to have the connection dropped half
// way through the answer (a connection dropped before any answer is one a browser quietly retries).
const host = { live: 'A', onRequest: null };
const server = http.createServer((req, res) => {
  const pathname = decodeURIComponent(new URL(req.url, 'http://host').pathname);
  const cut = host.onRequest?.(pathname, req.headers) === 'cut';
  const site = sites[host.live];
  const rel = path.posix.normalize(pathname).replace(/^\/+/, '');
  const name = rel === '' || rel.endsWith('/') ? `${rel}index.html` : rel;
  if (name.startsWith('..') || name === '_headers' || !site.files.has(name)) {
    res.writeHead(404, { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' }).end('not found');
    return;
  }
  const etag = `"${site.files.get(name).slice(0, 32)}"`;
  const headers = { ...site.headersFor(pathname), ETag: etag };
  if (!cut && req.headers['if-none-match'] === etag) {
    res.writeHead(304, headers).end();
    return;
  }
  const body = fs.readFileSync(path.join(site.root, name));
  res.writeHead(200, { ...headers, 'Content-Type': MIME[path.extname(name)] ?? 'application/octet-stream', 'Content-Length': body.length });
  if (cut) res.write(body.subarray(0, body.length >> 1), () => req.socket.destroy());
  else res.end(body);
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${server.address().port}/`;

let failures = 0;
function check(ok, what, detail = '') {
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${what}${detail ? ` (${detail})` : ''}`);
  if (!ok) failures++;
  return ok;
}

/** The build a response belongs to: 'A', 'B', null when both builds have that same file, or what is wrong with it. */
function buildOf(pathname, hash) {
  const byPath = sites.A.dir && pathname.includes(sites.A.dir) ? 'A' : sites.B.dir && pathname.includes(sites.B.dir) ? 'B' : null;
  const inA = sites.A.hashes.has(hash);
  const inB = sites.B.hashes.has(hash);
  if (!inA && !inB) return `bytes of neither build at ${pathname}`;
  if (byPath && !sites[byPath].hashes.has(hash)) return `bytes of the other build at ${pathname}`;
  return byPath ?? (inA && inB ? null : inA ? 'A' : 'B');
}

/**
 * A page in a browser of its own, with every response it receives traced to its build. The
 * responses are kept per load: a new load starts at each navigation of the page.
 */
async function openPage(browser, { serviceWorkers }) {
  const context = await browser.newContext({ serviceWorkers });
  const page = await context.newPage();
  const loads = [];
  const reading = new Set();
  page.on('request', (request) => {
    if (request.isNavigationRequest() && request.frame() === page.mainFrame()) loads.push({ files: [], lost: [] });
  });
  page.on('response', (response) => {
    const load = loads[loads.length - 1];
    if (!load || new URL(response.url()).origin !== new URL(base).origin) return;
    const pathname = new URL(response.url()).pathname;
    const read = (async () => {
      if (response.status() !== 200 && response.status() !== 304) {
        load.lost.push(`${response.status()} ${pathname}`);
        return;
      }
      const body = await response.body().catch(() => null);
      if (body !== null) load.files.push({ pathname, build: buildOf(pathname, sha(body)), fromWorker: response.fromServiceWorker() });
    })();
    reading.add(read);
    read.finally(() => reading.delete(read));
  });
  page.on('requestfailed', (request) => loads[loads.length - 1]?.lost.push(`cut ${new URL(request.url()).pathname}`));

  /** Where the page's start-up ended, once it has ended and the page has stopped reloading itself. */
  const settle = async () => {
    const deadline = Date.now() + BOOT_TIMEOUT_MS;
    let state = null;
    let stableSince = 0;
    let loadCount = -1;
    while (Date.now() < deadline) {
      const now = await page.evaluate(() => {
        const status = document.getElementById('status');
        if (!status || !(status.hidden || status.style.color !== '')) return null;
        const reload = document.getElementById('reload');
        return { running: status.hidden, message: status.hidden ? '' : status.textContent, reloadOffered: reload !== null && !reload.hidden };
      }).catch(() => null);
      if (now === null || loads.length !== loadCount) {
        stableSince = Date.now();
        loadCount = loads.length;
      }
      state = now;
      // A page that reloads itself does so within a moment of failing.
      if (state !== null && Date.now() - stableSince > 3000) break;
      await page.waitForTimeout(250);
    }
    await Promise.all([...reading]);
    const load = loads[loads.length - 1] ?? { files: [], lost: [] };
    const builds = [...new Set(load.files.map((file) => file.build).filter((build) => build !== null))];
    return { state, load, builds, loads: loads.length };
  };
  return { context, page, settle, close: () => context.close() };
}

const describe = (result) => {
  const where = result.state === null ? 'still on its loading line' : result.state.running ? 'running' : `stopped: "${result.state.message}"`;
  return `${where}, on files of ${result.builds.join(' and ') || 'no build'}, after ${result.loads} load(s)`;
};
/** The page runs, and everything its last load received is of one build: `wanted` if given. */
function requireWhole(result, what, wanted) {
  const whole = result.state?.running === true && result.builds.length === 1 && (wanted ? result.builds[0] === wanted : ['A', 'B'].includes(result.builds[0]));
  return check(whole, what, describe(result));
}

/** A switch during a load: what holds of the page afterwards, by itself or, for a page of the old scheme, after a reload. */
async function requireOneBuildAfterSwitch(session, what) {
  const result = await session.settle();
  if (!oldPage || result.state?.running === true) {
    requireWhole(result, what);
    return;
  }
  const clean = result.builds.every((build) => build === 'A');
  check(clean, `${what}: the old page did not run, and loaded nothing of B`, describe(result));
  await session.page.reload({ waitUntil: 'load' }).catch(() => {});
  requireWhole(await session.settle(), `${what}: a reload then runs B`, 'B');
}

/** The service worker caches of the page's origin: for each, the build its name says and what its entries really are. */
async function readCaches(page) {
  const found = await page.evaluate(async (prefix) => {
    const hex = (buffer) => [...new Uint8Array(buffer)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
    const out = [];
    for (const name of (await caches.keys()).filter((key) => key.startsWith(prefix))) {
      const cache = await caches.open(name);
      const entries = [];
      for (const request of await cache.keys()) {
        const body = await (await cache.match(request)).arrayBuffer();
        entries.push({ pathname: new URL(request.url).pathname, hash: hex(await crypto.subtle.digest('SHA-256', body)) });
      }
      out.push({ name, entries });
    }
    return out;
  }, CACHE_PREFIX);
  return found.map(({ name, entries }) => {
    const site = Object.values(sites).find((candidate) => CACHE_PREFIX + candidate.workerBuild === name);
    // What the build's worker is to hold: its directory's files, or all but itself under the old scheme.
    const expected = new Map();
    if (site) {
      for (const [file, hash] of site.files) {
        if (site.dir === null ? file !== 'sw.js' : `/${file}`.startsWith(site.dir)) expected.set(`/${file}`, hash);
      }
    }
    const wrong = entries.filter((entry) => expected.get(entry.pathname) !== entry.hash).map((entry) => entry.pathname);
    const missing = [...expected.keys()].filter((file) => !entries.some((entry) => entry.pathname === file));
    return { name, build: site?.label ?? '?', exact: site !== undefined && wrong.length === 0 && missing.length === 0, wrong, missing };
  });
}

const workerControls = (page) => page.evaluate(async () => {
  const registration = await navigator.serviceWorker.getRegistration();
  return registration?.active?.state === 'activated' && navigator.serviceWorker.controller !== null;
}).catch(() => false);

async function waitFor(page, test, timeoutMs) {
  for (const deadline = Date.now() + timeoutMs; Date.now() < deadline;) {
    if (await test()) return true;
    await page.waitForTimeout(250);
  }
  return false;
}

/** Replaces the live build by B the first time `matches(pathname, headers)` holds. Returns whether it has. */
function switchWhen(matches) {
  let switched = false;
  host.onRequest = (pathname, headers) => {
    if (!switched && matches(pathname, headers)) {
      switched = true;
      host.live = 'B';
    }
  };
  return () => switched;
}

const SCENARIOS = [];
const scenario = (name, options, body) => SCENARIOS.push({ name, options, body });

for (const label of ['A', 'B']) {
  scenario(`alone ${label}`, { serviceWorkers: 'block', live: label }, async (session) => {
    await session.page.goto(base, { waitUntil: 'load' });
    requireWhole(await session.settle(), `build ${label}, served alone, runs on its own files`, label);
  });
}
for (const serviceWorkers of ['block', 'allow']) {
  for (const point of SWITCH_POINTS) {
    const name = `switch before ${point}${serviceWorkers === 'allow' ? ', with a service worker' : ''}`;
    scenario(name, { serviceWorkers }, async (session) => {
      const switched = switchWhen((pathname, headers) => pathname.endsWith(point) && !String(headers.referer ?? '').endsWith('/sw.js'));
      await session.page.goto(base, { waitUntil: 'load' }).catch(() => {});
      await requireOneBuildAfterSwitch(session, 'the page runs on one build');
      check(switched(), 'the switch happened during the load');
    });
  }
}
scenario('revisit after the release', { serviceWorkers: 'block' }, async (session) => {
  await session.page.goto(base, { waitUntil: 'load' });
  requireWhole(await session.settle(), 'the first visit runs A', 'A');
  host.live = 'B';
  await session.page.goto(base, { waitUntil: 'load' });
  requireWhole(await session.settle(), 'the visit after the release runs B, whatever the browser had kept', 'B');
});
for (const point of CUT_POINTS) {
  scenario(`failure at ${point}`, { serviceWorkers: 'block', live: 'B' }, async (session) => {
    // Every request for the file, until the reload: what asks for it may ask again.
    host.onRequest = (pathname) => (pathname.endsWith(point) ? 'cut' : undefined);
    await session.page.goto(base, { waitUntil: 'load' }).catch(() => {});
    const result = await session.settle();
    check(result.state !== null, 'the page does not stay on its loading line', describe(result));
    check(result.state?.running === false && result.state.message !== '', 'it says that it failed', describe(result));
    host.onRequest = null;
    if (check(result.state?.reloadOffered === true, 'it offers a reload')) {
      await session.page.click('#reload');
      requireWhole(await session.settle(), 'the reload runs', 'B');
    }
  });
}
scenario('update of an installed service worker', { serviceWorkers: 'allow' }, async (session) => {
  const { page } = session;
  await page.goto(base, { waitUntil: 'load' });
  requireWhole(await session.settle(), 'the first visit runs A', 'A');
  if (!check(await waitFor(page, () => workerControls(page), WORKER_TIMEOUT_MS), "A's worker is installed and controls the page")) return;
  const before = await readCaches(page);
  check(before.length === 1 && before[0].build === 'A' && before[0].exact, "one cache, holding exactly A's files",
    before.map((cache) => `${cache.name}: ${cache.wrong.length} wrong, ${cache.missing.length} missing`).join('; '));

  host.live = 'B';
  // The next launch: the page comes from A's cache, the browser finds B's worker, and the page
  // moves over when that worker has taken B in.
  await page.reload({ waitUntil: 'load' }).catch(() => {});
  const onlyB = async () => {
    const now = await readCaches(page).catch(() => []);
    return now.length === 1 && now[0].build === 'B';
  };
  check(await waitFor(page, onlyB, WORKER_TIMEOUT_MS), "B's worker took over and A's cache is gone",
    (await readCaches(page).catch(() => [])).map((cache) => cache.name).join(', '));
  const moved = await session.settle();
  requireWhole(moved, 'the page moved to B by itself', 'B');
  const after = await readCaches(page);
  check(after.length === 1 && after[0].exact, "the one cache holds exactly B's files",
    after.map((cache) => `${cache.name}: ${cache.wrong.length} wrong, ${cache.missing.length} missing`).join('; '));

  await session.context.setOffline(true);
  await page.reload({ waitUntil: 'load' }).catch(() => {});
  const offline = await session.settle();
  requireWhole(offline, 'offline, the app starts on B', 'B');
  const notFromWorker = offline.load.files.filter((file) => !file.fromWorker).map((file) => file.pathname);
  check(offline.load.files.length > 0 && notFromWorker.length === 0 && offline.load.lost.length === 0,
    `offline, all ${offline.load.files.length} responses came from the worker`, [...notFromWorker, ...offline.load.lost].join(', '));
  await session.context.setOffline(false);
});
scenario("release during a service worker's install", { serviceWorkers: 'allow' }, async (session) => {
  const { page } = session;
  // The worker's own requests carry its script as their referrer; the tenth is well inside its list.
  let workerRequests = 0;
  const switched = switchWhen((pathname, headers) => String(headers.referer ?? '').endsWith('/sw.js') && ++workerRequests === 10);
  await page.goto(base, { waitUntil: 'load' });
  requireWhole(await session.settle(), 'the first visit runs A', 'A');
  if (!check(await waitFor(page, async () => switched(), WORKER_TIMEOUT_MS), 'the switch happened during the install')) return;
  // Give the interrupted install time to end, one way or the other.
  await page.waitForTimeout(5000);
  const caches = await readCaches(page);
  check(caches.every((cache) => cache.exact), 'every cache that was left holds one whole build',
    caches.map((cache) => `${cache.name}: ${cache.wrong.length} of another build, ${cache.missing.length} missing`).join('; ') || 'none left');
  await page.reload({ waitUntil: 'load' }).catch(() => {});
  await requireOneBuildAfterSwitch(session, 'the next launch runs on one build');
  const settled = async () => {
    const now = await readCaches(page).catch(() => []);
    return now.length === 1 && now[0].build === 'B' && now[0].exact;
  };
  check(await waitFor(page, settled, WORKER_TIMEOUT_MS), "B's worker ends up installed, alone, with exactly B's files");
  requireWhole(await session.settle(), 'and the page runs B', 'B');
});

const chosen = SCENARIOS.filter((entry) => !only || entry.name.includes(only));
if (chosen.length === 0) {
  console.error(`release_switch_check: no scenario's name contains "${only}". The scenarios:\n${SCENARIOS.map((entry) => `  ${entry.name}`).join('\n')}`);
  server.close();
  process.exit(2);
}

console.log(`A: ${sites.A.root} (build ${sites.A.workerBuild}${oldPage ? ', fixed names' : ''})`);
console.log(`B: ${sites.B.root} (build ${sites.B.workerBuild})`);
const browser = await chromium.launch({ args: CHROMIUM_ARGS });
const failed = [];
try {
  for (const entry of chosen) {
    console.log(entry.name);
    const before = failures;
    host.live = entry.options.live ?? 'A';
    host.onRequest = null;
    const session = await openPage(browser, entry.options);
    try {
      await entry.body(session);
    } catch (err) {
      check(false, 'the scenario ran to its end', err.message.split('\n')[0]);
    } finally {
      host.onRequest = null;
      await session.close().catch(() => {});
    }
    if (failures > before) failed.push(entry.name);
  }
} finally {
  await browser.close();
  server.closeAllConnections();
  server.close();
}
console.log(failed.length === 0
  ? `PASS ${chosen.length} scenario(s)`
  : `FAIL ${failed.length} of ${chosen.length} scenario(s): ${failed.join('; ')}`);
process.exit(failed.length === 0 ? 0 : 1);
