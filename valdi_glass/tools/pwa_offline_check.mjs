#!/usr/bin/env node
// Checks that a staged build of the page installs as an offline app and launches without a network.
//
//   node tools/pwa_offline_check.mjs <baseUrl>
//
// <baseUrl> is where a build staged by tools/stage_web_dist.sh is served (the worker as committed,
// BUILD_ID 'dev', caches nothing and is refused). The check, in Chromium through Playwright:
//
//   1. loads the page and waits until it has started the engine or said why it could not
//   2. waits for the service worker to be active and in control of the page
//   3. requires one cache, named after the build, holding exactly the worker's file list, all of
//      it from the build's own directory b/<build>/, every entry a complete, unredirected 200
//   4. goes offline, reloads, and requires that every request of the app was answered by the
//      worker, that the worker asked the network for nothing, that the page asked for nothing
//      but the document and files of its build's directory, that the document, the modules, the
//      Wasm module and the fonts were among them, and that the page ended where it did online
//
// Exits 0 when all of it holds, 1 otherwise. It reads the site and writes nothing to it.
import { createRequire } from 'node:module';

const { chromium } = createRequire(import.meta.url)('playwright');

const CHROMIUM_ARGS = [
  '--enable-unsafe-webgpu',
  '--enable-features=Vulkan,WebGPU',
  '--use-vulkan=swiftshader',
  '--use-angle=swiftshader',
  '--ignore-gpu-blocklist',
];
const CACHE_PREFIX = 'neovaldi-shell-';
const INSTALL_TIMEOUT_MS = Number(process.env.PWA_CHECK_INSTALL_TIMEOUT_MS ?? 120000);
const BOOT_TIMEOUT_MS = 120000;

const baseArg = process.argv[2];
if (!baseArg) {
  console.error('usage: pwa_offline_check.mjs <baseUrl>');
  process.exit(1);
}
const base = new URL(baseArg.endsWith('/') ? baseArg : `${baseArg}/`);

let failures = 0;
// A list for a message: its length and its first few items.
function few(items) {
  return items.length <= 3 ? items.join(', ') : `${items.length}: ${items.slice(0, 3).join(', ')}, ...`;
}

function check(ok, what, detail = '') {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}${detail ? ` (${detail})` : ''}`);
  if (!ok) failures++;
  return ok;
}

// Where the page's start-up ended: the engine loaded and initialised, or the failure it shows.
async function bootOutcome(page) {
  await page.waitForFunction(
    () => {
      const status = document.getElementById('status');
      return status !== null && (status.hidden || status.style.color !== '');
    },
    null,
    { timeout: BOOT_TIMEOUT_MS },
  );
  return page.evaluate(() => {
    const status = document.getElementById('status');
    return {
      canvas: document.getElementById('gpu-canvas') !== null,
      webgpu: 'gpu' in navigator,
      engineLoaded: window.__pwaCheckEngineLoaded === true,
      running: status.hidden,
      message: status.hidden ? '' : status.textContent,
    };
  });
}

function describe(outcome) {
  if (outcome.running) return 'engine loaded and running';
  return `${outcome.engineLoaded ? 'engine loaded, then' : 'engine not loaded:'} "${outcome.message}"`;
}

async function run(browser) {
  const context = await browser.newContext();
  await context.addInitScript(() => {
    window.__neovaldiHooks = { engineLoaded() { window.__pwaCheckEngineLoaded = true; } };
  });

  const workerSource = await (await context.request.get(new URL('sw.js', base).href)).text();
  const buildId = /^const BUILD_ID = '([^']*)';$/m.exec(workerSource)?.[1];
  const shellText = /^const SHELL = (\[.*\]);$/m.exec(workerSource)?.[1];
  const entryText = /^const ENTRY = (\[.*\]);$/m.exec(workerSource)?.[1];
  if (!check(buildId !== undefined && shellText !== undefined && entryText !== undefined,
    'sw.js carries a build id and its file lists')) return;
  if (!check(buildId !== 'dev', 'the build is staged', `build ${buildId}`)) return;
  const shell = JSON.parse(shellText);
  const entry = JSON.parse(entryText);
  // An empty list would make every "all of them" below true of nothing.
  if (!check(shell.length > 0 && entry.includes('index.html') && entry.every((path) => shell.includes(path)),
    'the file list is not empty, and the files served at the top are among it')) return;
  const buildDir = new URL(`b/${buildId}/`, base);
  const shellUrls = shell.map((path) => new URL(path, buildDir).href);
  console.log(`     build ${buildId}, ${shell.length} files`);

  // Online: the first launch, which installs the worker.
  const page = await context.newPage();
  const pageErrors = [];
  page.on('pageerror', (err) => pageErrors.push(err.message));
  await page.goto(base.href, { waitUntil: 'load' });
  const online = await bootOutcome(page);
  console.log(`     online: ${describe(online)}${online.webgpu ? '' : ' [no WebGPU in this browser]'}`);
  check(online.canvas, 'online: the page has its canvas');

  // Polled from here: the page may be reloaded under the check, by itself, when a worker takes over.
  const workerState = () => page.evaluate(async () => {
    const registration = await navigator.serviceWorker.getRegistration();
    if (!registration) return 'no registration';
    if (registration.active?.state === 'activated' && navigator.serviceWorker.controller !== null) return null;
    return `installing=${registration.installing?.state} waiting=${registration.waiting?.state} active=${registration.active?.state}`;
  }).catch((err) => err.message.split('\n')[0]);
  let worker = await workerState();
  for (const deadline = Date.now() + INSTALL_TIMEOUT_MS; worker !== null && Date.now() < deadline; worker = await workerState()) {
    await page.waitForTimeout(250);
  }
  if (!check(worker === null, 'the service worker is active and controls the page', worker ?? '')) return;

  const cached = await page.evaluate(async (prefix) => {
    const names = (await caches.keys()).filter((name) => name.startsWith(prefix));
    const entries = {};
    for (const name of names) {
      const cache = await caches.open(name);
      entries[name] = [];
      for (const request of await cache.keys()) {
        const response = await cache.match(request);
        const bytes = (await response.arrayBuffer()).byteLength;
        entries[name].push({ url: request.url, status: response.status, redirected: response.redirected, bytes });
      }
    }
    return entries;
  }, CACHE_PREFIX);
  const cacheName = CACHE_PREFIX + buildId;
  const names = Object.keys(cached);
  check(names.length === 1 && names[0] === cacheName, 'one cache, named after the build', names.join(', ') || 'none');
  const entries = cached[cacheName] ?? [];
  const cachedUrls = new Set(entries.map((entry) => entry.url));
  const missing = shellUrls.filter((url) => !cachedUrls.has(url));
  const extra = entries.filter((entry) => !shellUrls.includes(entry.url)).map((entry) => entry.url);
  check(missing.length === 0, `all ${shell.length} files are in the cache`, missing.length ? `missing ${few(missing)}` : `${entries.length} entries`);
  check(extra.length === 0, 'the cache holds nothing else', few(extra));
  const unusable = entries.filter((entry) => entry.status !== 200 || entry.redirected || entry.bytes === 0);
  check(unusable.length === 0, 'every entry is a complete, unredirected 200', unusable.map((entry) => entry.url).join(', '));

  // Offline: the next launch.
  const appRequests = [];
  const failed = [];
  const workerRequests = [];
  const isAppRequest = (request) => request.method() === 'GET' && new URL(request.url()).origin === base.origin
    && request.serviceWorker() === null && request.frame() === page.mainFrame();
  const onRequest = (request) => {
    if (request.serviceWorker() !== null) workerRequests.push(request.url());
  };
  const onFinished = async (request) => {
    if (!isAppRequest(request)) return;
    const response = await request.response();
    appRequests.push({ url: request.url(), status: response?.status(), fromWorker: response?.fromServiceWorker() === true, type: request.resourceType() });
  };
  const onFailed = (request) => {
    if (isAppRequest(request)) failed.push(`${request.url()} ${request.failure()?.errorText ?? ''}`);
  };
  context.on('request', onRequest);
  context.on('requestfinished', onFinished);
  context.on('requestfailed', onFailed);
  pageErrors.length = 0;
  await context.setOffline(true);
  const reloaded = await page.reload({ waitUntil: 'load' }).then(() => null, (err) => err.message.split('\n')[0]);
  if (!check(reloaded === null, 'offline: the page loads', reloaded ?? '')) return;
  const offline = await bootOutcome(page);
  // Let the last responses be recorded.
  await page.waitForTimeout(500);
  console.log(`     offline: ${describe(offline)}`);

  const pathOf = (url) => new URL(url).pathname;
  const served = (test) => appRequests.filter((request) => test(pathOf(request.url)));
  check(failed.length === 0, 'offline: no request of the app failed', failed.join('; '));
  const notFromWorker = appRequests.filter((request) => !request.fromWorker || request.status !== 200);
  check(notFromWorker.length === 0, `offline: all ${appRequests.length} requests of the app were answered by the worker`,
    notFromWorker.map((request) => `${pathOf(request.url)} ${request.status}`).join(', '));
  check(workerRequests.length === 0, 'offline: the worker asked the network for nothing', workerRequests.join(', '));
  check(appRequests.some((request) => request.type === 'document'), 'offline: the document came from the worker');
  const entryUrls = new Set([base.href, ...entry.map((path) => new URL(path, base).href)]);
  const outside = appRequests
    .map((request) => request.url.split(/[?#]/)[0])
    .filter((url) => !entryUrls.has(url) && !url.startsWith(buildDir.href));
  check(outside.length === 0, `offline: beyond the document, the page asked only for files of b/${buildId}/`, few(outside));
  const modules = shell.filter((path) => path.endsWith('.mjs') && !path.includes('/'));
  // Some are imported only where they are needed (rhi_webgl2.mjs, without WebGPU): the page asks for
  // those here, as it would have to there.
  const unasked = modules.filter((path) => served((p) => p.endsWith(`/${path}`)).length === 0);
  await page.evaluate((urls) => Promise.allSettled(urls.map((url) => fetch(url).then((r) => r.arrayBuffer()))),
    unasked.map((path) => new URL(path, buildDir).href));
  await page.waitForTimeout(500);
  const modulesServed = modules.filter((path) => served((p) => p.endsWith(`/${path}`)).some((r) => r.fromWorker && r.status === 200));
  check(modules.length > 0 && modulesServed.length === modules.length, `offline: all ${modules.length} page modules came from the worker`,
    modules.filter((path) => !modulesServed.includes(path)).join(', '));
  check(served((p) => p.endsWith('.wasm')).length > 0, 'offline: the Wasm module came from the worker');
  const fonts = shell.filter((path) => /^fonts\/.*\.ttf$/.test(path));
  const fontsServed = fonts.filter((path) => served((p) => p.endsWith(`/${path}`)).length > 0);
  check(fonts.length > 0 && fontsServed.length === fonts.length, `offline: all ${fonts.length} fonts came from the worker`,
    fonts.filter((path) => !fontsServed.includes(path)).join(', '));
  check(offline.canvas, 'offline: the page has its canvas');
  check(
    offline.engineLoaded === online.engineLoaded && offline.running === online.running && offline.message === online.message,
    'offline: the page ends where it did online',
    `online ${describe(online)}; offline ${describe(offline)}`,
  );
  check(pageErrors.length === 0, 'offline: no uncaught error in the page', pageErrors.join('; '));
  if (!online.running) {
    console.log('     note: the engine did not run in this browser, so only the path up to that failure was compared');
  }
}

const browser = await chromium.launch({ args: CHROMIUM_ARGS });
try {
  await run(browser);
} catch (err) {
  check(false, 'the check ran to its end', err.message.split('\n')[0]);
} finally {
  await browser.close();
}
console.log(failures === 0 ? `PASS ${base.href}` : `FAIL ${base.href}: ${failures} check(s) failed`);
process.exit(failures === 0 ? 0 : 1);
