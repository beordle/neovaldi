// Checks in a real browser that an app's files are there again when its page is.
//
//   node valdi_swiftui/tools/files_check.mjs <baseUrl> [folder for pictures] [--seeds 40] [--from 1] [--measure] [--only <pattern>]
//
// `baseUrl` is that of a folder made by stage_web.sh and served (valdi_glass/tools/serve_webgpu.py). First the page's files alone, without an app:
// anything is done to them (valdi_glass/tools/files_model.mjs) while the page is loaded again, closed or crashes at any moment, and the next page has to find
// them as they were at one. Then the demo's `--gallery files`, used and loaded again. `--measure` says how long an app waits for its files.
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { isSame } from '../../valdi_glass/tools/files_model.mjs';
import { CHROMIUM_ARGS, PHONE, Session, chromium, sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const take = (name) => { const at = args.indexOf(name); return at < 0 ? undefined : args.splice(at, name === '--measure' ? 1 : 2).at(-1); };
const seeds = Number(take('--seeds') ?? 40);
const first = Number(take('--from') ?? 1);
const measures = take('--measure') !== undefined;
const only = new RegExp(take('--only') ?? '');
const [baseUrl, outDir] = args;
if (!baseUrl) {
  console.error('usage: node files_check.mjs <baseUrl> [folder for pictures] [--seeds <count>] [--from <seed>] [--measure] [--only <pattern>]');
  process.exit(2);
}
if (outDir) mkdirSync(outDir, { recursive: true });
const site = baseUrl.replace(/\/$/, '');

// One that keeps what pages leave: the pages of a test otherwise have a browser of their own each.
const profile = mkdtempSync(`${tmpdir()}/files-check-`);
const context = await chromium.launchPersistentContext(profile, {
  args: CHROMIUM_ARGS, viewport: { width: PHONE.width, height: PHONE.height }, hasTouch: true, locale: 'en-US', deviceScaleFactor: 2,
});
const tools = new URL('../../valdi_glass/tools/', import.meta.url);
await context.route('**/checks/**', (route) => {
  const name = new URL(route.request().url()).pathname.split('/checks/')[1];
  const type = name.endsWith('.mjs') ? 'text/javascript' : 'text/html';
  // What the tools import from `../web/` is what is served.
  const body = type === 'text/html' ? '<!doctype html><title>files</title>' : readFileSync(new URL(name, tools), 'utf8').replaceAll("'../web/", "'../");
  return route.fulfill({ body, contentType: `${type}; charset=utf-8`, headers: { 'Cross-Origin-Embedder-Policy': 'credentialless', 'Cross-Origin-Opener-Policy': 'same-origin' } });
});

let failed = 0;
async function step(name, run) {
  if (!only.test(name)) return;
  try {
    const said = await run();
    console.log(`ok    ${name}${said ? `: ${said}` : ''}`);
  } catch (error) {
    failed += 1;
    console.log(`FAIL  ${name}: ${String(error.stack ?? error).slice(0, 900)}`);
  }
}
const check = (holds, what) => { if (!holds) throw new Error(what); };

/** A page with files and nothing else, which are those of `id`. */
async function open(id, seed = 1) {
  const page = await context.newPage();
  page.logs = [];
  page.on('console', (message) => page.logs.push(message.text()));
  page.on('pageerror', (error) => page.logs.push(String(error)));
  await page.goto(`${site}/checks/page.html`);
  await start(page, id, seed);
  return page;
}
const start = (page, id, seed) => page.evaluate(async ([id, seed]) => {
  const { MemoryFiles } = await import('../page_files.mjs');
  const { keepFiles } = await import('../page_kept_files.mjs');
  const model = await import('./files_model.mjs');
  const { program } = await import('./wasi_program.mjs');
  const files = new MemoryFiles(), notes = [];
  const begin = performance.now();
  const kept = await keepFiles(files, { ...model.PLACE, id, notify: (what) => notes.push(what) });
  const took = performance.now() - begin;
  Object.assign(globalThis, { files, kept, notes, model, took, app: program(files, 8 << 20), random: model.randomFrom(seed) });
}, [id, seed]);
const rest = (page) => page.waitForFunction(() => kept.isKept);
const look = (page) => page.evaluate(() => model.look(files));

await step('the files are as they were at one moment, whenever the page ends', async () => {
  let ends = 0;
  for (let seed = first; seed < first + seeds; seed++) {
    const { randomFrom } = await import('../../valdi_glass/tools/files_model.mjs');
    const random = randomFrom(seed);
    let possible, ended;
    for (let session = 0; session < 4; session++) {
      const page = await open(`random ${seed}`, seed * 10 + session);
      if (session === 0) await rest(page);
      const found = await look(page);
      const at = possible?.findIndex((state) => isSame(state, found));
      if (at === -1) {
        const other = (state) => [...new Set([...Object.keys(state), ...Object.keys(found)])].filter((path) => `${state[path]}` !== `${found[path]}`)
          .map((path) => `${path} is ${found[path]}, not ${state[path]}`).join('\n  ');
        throw new Error(`The files are as they never were (seed ${seed}, page ${session}, after ${ended}). There were ${possible.length} moments. At the last\n  ${other(possible.at(-1))}\n at the first\n  ${other(possible[0])}\n${page.logs.join('\n')}`);
      }
      possible = [found];
      await page.evaluate(() => { globalThis.expected = model.Model.of(files); });
      for (let left = 3 + random.below(12); left > 0; left--) {
        possible.push(await page.evaluate((large) => {
          for (let n = 1 + random.below(3); n > 0; n--) model.act(random, expected, app, large);
          return model.compare(files, expected);
        }, seed % 4 === 0 ? 0.2 : 0));
        if (random.chance(0.15)) {
          await rest(page);
          possible = [possible.at(-1)];
        }
      }
      await sleep(random.of([0, 0, 1, 5, 20]));
      const end = random.of(['close', 'reload', 'crash', 'worker']);
      ends += 1;
      ended = end;
      if (end === 'reload') {
        // What is larger than a page can put away at once is the user's to wait for: the browser asks them.
        if (seed % 4 === 0) await rest(page);
        // The last changes are made as the page is left, which is when an app saves. None may be lost.
        await page.evaluate((path) => {
          // A browser fetches nothing for a page that is being left: what is large can not be read any more.
          const before = model.look(files);
          addEventListener('visibilitychange', () => {
            files.write(path, new Uint8Array(100).fill(9));
            queueMicrotask(() => localStorage.setItem('last', JSON.stringify(model.look(files, before))));
          }, { capture: true });
        }, '/home/left');
        await page.reload();
        possible = [JSON.parse(await page.evaluate(() => localStorage.getItem('last')))];
        await page.close();
      } else if (end === 'crash') {
        const cdp = await context.newCDPSession(page);
        cdp.send('Page.crash').catch(() => {});
        await page.waitForEvent('crash');
        await page.close();
      } else if (end === 'worker') {
        await Promise.race([page.close(), sleep(3000)]);
      } else await page.close({ runBeforeUnload: true });
      while (context.pages().includes(page)) await sleep(20);
    }
  }
  return `${ends} times`;
});

await step('a second page of the app reads the files, changes none, and has them when it asks', async () => {
  const first = await open('two');
  await first.evaluate(() => files.write('/home/a', new Uint8Array([1])));
  await rest(first);
  const second = await open('two');
  check((await second.evaluate(() => [kept.isReadOnly, notes.join(), files.read('/home/a')[0], app.open('home/a').error].join())) === 'true,elsewhere,1,69', 'It has them to write');
  await first.evaluate(() => { files.write('/home/a', new Uint8Array([2])); });
  await Promise.all([second.waitForEvent('load'), second.evaluate(() => kept.takeOver())]);
  await start(second, 'two', 1);
  check(await second.evaluate(() => !kept.isReadOnly && files.read('/home/a')[0] === 2), 'It does not have them');
  check((await first.evaluate(() => [kept.isReadOnly, notes.join()].join())) === 'true,elsewhere', 'The first one still has them');
  await first.close();
  await second.close();
});

await step('each app has files of its own', async () => {
  const [one, two] = [await open('/one/'), await open('/two/')];
  await one.evaluate(() => files.write('/home/a', new Uint8Array([1])));
  await rest(one);
  check(await two.evaluate(() => !kept.isReadOnly && files.list('/home').length === 0), 'They have the same');
  await one.close();
  await two.close();
});

await step('a full disk is an error of the app, and what is removed makes room', async () => {
  const page = await context.newPage();
  await page.goto(`${site}/checks/page.html`);
  // What the others left would count as well, which a page that was just closed may still hold.
  await page.waitForFunction(async () => {
    try { await (await navigator.storage.getDirectory()).removeEntry('neovaldi-apps', { recursive: true }); return true; } catch { return false; }
  });
  await start(page, 'full', 1);
  const cdp = await context.newCDPSession(page);
  await cdp.send('Storage.overrideQuotaForOrigin', { origin: new URL(site).origin, quotaSize: 16 << 20 });
  await rest(page);
  const write = () => page.evaluate(() => {
    const { descriptor } = app.open('home/film', 1);
    const errors = [];
    for (let at = 0; at < 20; at += 1) errors.push(app.put(descriptor, new Uint8Array(1 << 20).fill(at + 1), at << 20));
    app.wasi.fd_close(descriptor);
    return errors.join();
  });
  // A browser may say that there is more room than there is, for nobody to be known by it. Then the disk is found full a moment later: the user
  // is told, and the app with whatever it writes next.
  const [first] = [await write(), await page.waitForFunction(() => notes.includes('full'))];
  const second = await write();
  check(/^(0,)*51/.test(second), second);
  await page.evaluate(() => { files.remove('/home/film'); files.write('/home/small', new Uint8Array(100000)); });
  await rest(page);
  check(await page.evaluate(() => notes.at(-1) === undefined), 'The user is not told that it is over');
  await page.reload();
  await start(page, 'full', 1);
  check((await page.evaluate(() => files.list('/home').join())) === '/home/small', 'It is not there');
  await cdp.send('Storage.overrideQuotaForOrigin', { origin: new URL(site).origin });
  await page.close();
  return `${first}, then ${second}`;
});

await step('a browser that keeps nothing runs the app in memory, and says so once', async () => {
  const page = await context.newPage();
  page.on('console', (message) => (page.logs ??= []).push(message.text()));
  await page.addInitScript(() => { StorageManager.prototype.getDirectory = undefined; });
  await page.route('**/page_files_worker.mjs', async (route) => {
    const answer = await route.fetch();
    await route.fulfill({ response: answer, body: `Object.defineProperty(navigator.storage, 'getDirectory', { value: undefined });\n${(await answer.text()).replace(/^import.*$/m, '')}` });
  });
  await page.goto(`${site}/checks/page.html`);
  await start(page, 'none', 1);
  check(await page.evaluate(() => { files.write('/home/a', new Uint8Array([1])); return kept === undefined && files.read('/home/a')[0] === 1; }), 'It does not run');
  check(page.logs.length === 1 && page.logs[0].startsWith('[files]'), page.logs.join(' | '));
  await page.close();
  return page.logs[0];
});

await step('a browser in which nothing may wait has it all in memory', async () => {
  const page = await open('no waiting');
  await page.evaluate(() => { files.write('/home/large', new Uint8Array(5 << 20).fill(8)); });
  await rest(page);
  await page.addInitScript(() => { XMLHttpRequest.prototype.open = () => { throw new Error('Not here'); }; });
  await page.reload();
  await start(page, 'no waiting', 1);
  check(await page.evaluate(() => files.read('/home/large').at(-1) === 8), 'It is not read');
  await page.close();
});

if (measures) {
  for (const [name, count, size] of [['1 file', 1, 1000], ['1000 files of 20 KB', 1000, 20000], ['10000 files of 1 KB', 10000, 1000], ['1 file of 300 MB', 1, 300 << 20], ['30 files of 10 MB', 30, 10 << 20]]) {
    await step(`how long an app waits for ${name}`, async () => {
      const page = await open(name);
      const wrote = await page.evaluate(async ([count, size]) => {
        const begin = performance.now();
        for (let i = 0; i < count; i++) {
          const file = files.create(`/home/Documents/${i % 100}/${i}`);
          const part = new Uint8Array(Math.min(size, 1 << 20)).fill(i + 1);
          for (let at = 0; at < size; at += part.length) file.write(part.subarray(0, size - at), at);
          if (size > 1 << 20) while (!kept.isKept) await new Promise((later) => { setTimeout(later, 5); });
        }
        while (!kept.isKept) await new Promise((later) => { setTimeout(later, 5); });
        return performance.now() - begin;
      }, [count, size]);
      await page.reload();
      await start(page, name, 1);
      const said = await page.evaluate(async ([count, size]) => {
        const time = (run) => { const begin = performance.now(); run(); return (performance.now() - begin).toFixed(1); };
        const last = files.list('/home/Documents').at(-1);
        const { descriptor } = app.open(last.slice(1));
        return [took.toFixed(0), time(() => app.get(descriptor, Math.floor(size / 2), 1000)), time(() => app.get(descriptor, 0, Math.min(size, 1 << 20))),
          files.list('/home').length === count];
      }, [count, size]);
      const cdp = await context.newCDPSession(page);
      await cdp.send('HeapProfiler.collectGarbage');
      const { usedSize, backingStorageSize = 0 } = await cdp.send('Runtime.getHeapUsage');
      await page.evaluate(() => files.remove('/home/Documents'));
      await rest(page);
      await page.close();
      check(said[3], 'Some are missing');
      return `${said[0]} ms to have them, ${said[1]} ms for 1000 bytes in the middle of the last, ${said[2]} ms for its first MB, ${((usedSize + backingStorageSize) / 1e6).toFixed(0)} MB in memory; written in ${wrote.toFixed(0)} ms`;
    });
  }
}

// The app, on pages that have one browser.
await context.addInitScript(() => { window.__neovaldiHooks = { engineLoaded({ mod }) { window.__smokeEngine = mod; }, appLaunch: { options: ['--gallery', 'files'] } }; });
async function openApp(page) {
  const session = new Session(context, page ?? await context.newPage(), undefined, PHONE);
  session.page.setDefaultTimeout(120000);
  session.page.on('console', (message) => session.logs.push({ type: message.type(), text: message.text() }));
  session.page.on('pageerror', (error) => session.logs.push({ type: 'pageerror', text: String(error) }));
  await session.page.goto(`${site}/index.html`);
  await comes(session);
  return session;
}
const names = async (session) => (await session.tree()).map((node) => node.name);
const comes = (session) => session.waitFor(async () => (await names(session)).includes('Starts'), 90000, 200, 'the app');
const shows = async (session, text) => {
  try {
    await session.waitFor(async () => (await names(session)).join(', ').includes(text), 15000, 100, `"${text}" to show`);
  } catch (error) { throw new Error(`${error.message}: ${(await names(session)).join(' | ')}`); }
};
/** Once it is where it stays: rows move when others come. */
async function tap(session, name) {
  let before;
  await session.waitFor(async () => {
    const { x, y } = await session.find(name), now = `${x} ${y}`;
    const isStill = now === before;
    before = now;
    return isStill;
  }, 20000, 250, `${name} to stand still`);
  await session.tap(name);
}
const hides = (session, text) => session.waitFor(async () => !(await names(session)).join(', ').includes(text), 15000, 100, `"${text}" to go`);
const shot = async (session, name) => {
  if (!outDir) return;
  await session.settle(undefined, { atLeastMs: 1500 });
  await session.page.screenshot({ path: `${outDir}/${name}.png` });
};
const isClean = (session) => check(session.badLogs().length === 0, `The page logged ${session.badLogs()[0]}`);

await step('an app finds its files and settings when its page is loaded again', async () => {
  const session = await openApp();
  await shows(session, 'Application Support, new');
  for (let i = 1; i <= 3; i++) {
    await tap(session, 'Add a note');
    await shows(session, `${i}.txt, note ${i}`);
  }
  await tap(session, '1.txt, note 1');
  await shows(session, '1.txt, note 1!');
  await tap(session, 'Rename the first');
  await shows(session, 'renamed 1.txt, note 1!');
  await tap(session, 'Remove the last');
  await hides(session, 'renamed 1.txt');
  await session.tap((await session.all('Kept by the app')).find((node) => node.role === 'checkbox'));
  await tap(session, /^Names/);
  await tap(session, /^Names: n1/);
  // At once: nothing says that the page is about to go.
  await tap(session, /^Counted/);
  await tap(session, /^Counted/);
  await shows(session, 'Counted in this window: 2');
  await session.page.reload();
  await comes(session);
  for (const text of ['2.txt, note 2', '3.txt, note 3', 'left.txt, saved when the app was left', 'Counted in this window: 2', 'Names: n1, n2', 'Application Support, kept', 'Caches, kept', 'tmp, new', 'Starts, 2']) await shows(session, text);
  // It has kept something of the user's.
  check(await session.page.evaluate(() => localStorage.getItem('neovaldi-files-asked')) === 'page', 'The browser was not asked to keep them');
  check((await session.all('Kept by the app')).some((node) => node.selected), 'The toggle is not on');
  await shot(session, 'files-after-reload');
  isClean(session);
  await session.page.close();
});
await step('what belongs to the window is gone with it, and the rest is not', async () => {
  const session = await openApp();
  for (const text of ['2.txt, note 2', 'Counted in this window: 0', 'Names: n1, n2', 'Starts, 3']) await shows(session, text);
  check(await session.page.getByRole('status').count() === 0, 'The first page does not have the files');
  isClean(session);
  const second = await openApp();
  for (const text of ['2.txt, note 2', 'Caches, kept']) await shows(second, text);
  const said = second.page.getByRole('status');
  check(/open in another page/.test(await said.textContent()), 'Nothing says that this page keeps nothing');
  await tap(second, 'Add a note');
  await shows(second, 'The volume is read only');
  await shot(second, 'files-in-a-second-page');
  isClean(second);
  await tap(session, 'Add a note');
  await shows(session, '4.txt');
  await Promise.all([second.page.waitForEvent('load'), said.getByRole('button', { name: 'Use Here' }).click()]);
  await comes(second);
  await shows(second, '4.txt');
  await tap(second, 'Add a note');
  await shows(second, '5.txt');
  check(await session.page.getByRole('status').count() === 1, 'The first page does not say that it keeps nothing any more');
  await session.page.close();
  await second.page.close();
});
await step('a new version of the app finds the files of the old one', async () => {
  // The same address with another program.
  await context.route('**/app.wasm', async (route) => {
    const answer = await route.fetch();
    // One more section that means nothing.
    await route.fulfill({ response: answer, body: Buffer.concat([await answer.body(), Buffer.from([0, 4, 3, 110, 101, 119])]) });
  });
  const session = await openApp();
  await shows(session, '5.txt');
  isClean(session);
  await context.unroute('**/app.wasm');
  await session.page.close();
});

await context.close();
rmSync(profile, { recursive: true });
console.log(failed === 0 ? 'All steps passed.' : `${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
