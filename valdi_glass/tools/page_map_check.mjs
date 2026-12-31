// How the page draws maps, in a browser and without an app: what an app is told of a source that answers, refuses, stalls or has nothing, how long dashes
// are, that a map at rest rests, and that a page has as many maps as an app wants. The map is a small world of our own (valdi_swiftui/tools/map_tiles.mjs).
//
//   NODE_PATH=$(npm root -g) node valdi_glass/tools/page_map_check.mjs [part of a check's name]
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { serve } from '../../valdi_swiftui/tools/map_tiles.mjs';
import { RENDERERS } from '../web/page_map.mjs';
import { launchBrowser, sleep } from './visual/smoke_lib.mjs';

const web = new URL('../web/', import.meta.url);
const site = createServer(async (request, response) => {
  const { pathname } = new URL(request.url, 'http://x');
  if (pathname === '/') return response.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html><title>maps</title>');
  try {
    const file = await readFile(new URL(`.${pathname}`, web));
    return response.writeHead(200, { 'content-type': 'text/javascript' }).end(file);
  } catch { return response.writeHead(404).end(); }
});
await new Promise((ready) => { site.listen(0, '127.0.0.1', ready); });
const tiles = await serve(0);
const own = `http://127.0.0.1:${tiles.port}`;
const browser = await launchBrowser();
let failed = 0;

/** A page that shows maps as an app does: a picture when it is told that there is something to draw, one in each frame at most. */
async function open() {
  const page = await browser.newPage({ viewport: { width: 400, height: 400 } });
  await page.context().grantPermissions(['local-network-access']).catch(() => {});
  await page.addInitScript(() => {
    globalThis.clears = 0;
    const { clear } = WebGL2RenderingContext.prototype;
    WebGL2RenderingContext.prototype.clear = function (...all) { globalThis.clears += 1; return clear.apply(this, all); };
  });
  await page.goto(`http://127.0.0.1:${site.address().port}/`);
  await page.evaluate(async () => {
    const { Maps } = await import('/page_map.mjs');
    let count = 0;
    globalThis.show = (address, look = { language: 'en', isStill: true }, view = {}) => {
      const end = new AbortController();
      const number = ++count;
      const told = [];
      const one = { told, view: { width: 200, height: 200, scale: 1, longitude: 13.405, latitude: 52.52, zoom: 13, heading: 0, pitch: 0, ...view }, picture: undefined, number, close: () => end.abort() };
      const maps = new Maps({ hold: (canvas) => {
        // As the engine does: what is on the canvas is taken over at once.
        const context = Object.assign(document.createElement('canvas'), { width: canvas.width, height: canvas.height }).getContext('2d', { willReadFrequently: true });
        context.drawImage(canvas, 0, 0);
        // A 2D canvas draws when it likes, and only what is read is there for sure.
        context.getImageData(0, 0, 1, 1);
        one.picture = context;
        return 1;
      } }, address);
      // One for all maps with the same source, as on the page of an app.
      one.maps = (globalThis.pages ??= new Map()).get(address) ?? maps;
      globalThis.pages.set(address, one.maps);
      const take = maps._pictures;
      one.draw = () => {
        one.maps._pictures = take;
        one.maps.draw({ map: number, ...one.view });
      };
      let isAsked = false;
      one.ask = () => {
        if (isAsked) return;
        isAsked = true;
        requestAnimationFrame(() => { isAsked = false; one.draw(); });
      };
      one.maps.open(look, { number, signal: end.signal, tell: (event) => {
        told.push(event);
        if (event.state === 'ready' || event.state === 'changed') one.ask();
      } });
      return one;
    };
    globalThis.colors = (one) => {
      const { data } = one.picture.getImageData(0, 0, one.picture.canvas.width, one.picture.canvas.height);
      return new Set(new Uint32Array(data.buffer)).size;
    };
  });
  return page;
}
const waitFor = (page, is, patience = 30000) => page.waitForFunction(is, undefined, { timeout: patience, polling: 50 });
async function check(name, run) {
  if (!name.includes(process.argv[2] ?? '')) return;
  Object.assign(tiles.answer, { status: 200, tiles: 200, isMute: false, tilesAreMute: false });
  const page = await open();
  try {
    await run(page);
    console.log(`ok    ${name}`);
  } catch (error) {
    failed += 1;
    console.log(`FAIL  ${name}: ${error.stack.slice(0, 700)}`);
  } finally { await page.close(); }
}
const told = (page) => page.evaluate(() => map.told.filter(({ state }) => state !== 'changed' && state !== 'idle'));

await check('whose data it is, is told wherever the source says so', async (page) => {
  for (const path of ['/tiles.json', '/linked.json', '/style.json']) {
    await page.evaluate((address) => { globalThis.map = show(address); }, `${own}${path}`);
    await waitFor(page, () => map.told.some(({ attribution }) => attribution?.length));
    const { attribution } = (await told(page)).findLast((event) => event.attribution);
    assert.match(attribution[0].text, path === '/style.json' ? /Marks/ : /Testland Survey/);
    await page.evaluate(() => map.close());
  }
});

await check('dashes are as long as the app wants them, at every zoom and on the way', async (page) => {
  await page.evaluate((address) => {
    globalThis.map = show(address, undefined, { latitude: 52.5203 });
    const points = [[[13.3, 52.5203], [13.5, 52.5203]]];
    map.maps.shapes({ map: map.number, steps: [{ above: 'names', line: { cap: 'butt', join: 'miter', miter: 10, dash: [2, 2], width: 10, shapes: [{ color: [1, 0, 0, 1], width: 10, points }] } }] });
  }, `${own}/tiles.json`);
  await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
  // Each run of red that is there from its start to its end.
  const runs = () => page.evaluate(() => {
    const { data } = map.picture.getImageData(0, 100, 200, 1);
    const red = Array.from({ length: 200 }, (_, x) => data[x * 4] > 200 && data[x * 4 + 1] < 120);
    const all = [];
    for (let x = 1, start = 0; x < 200; x += 1) if (red[x] !== red[x - 1]) { all.push({ isRed: red[x - 1], length: x - start, start }); start = x; }
    return all.filter(({ start }) => start > 0);
  });
  for (const zoom of [13, 13.3, 13.5, 13.95, 14.05, 15.7, 14.6, 13.98]) {
    await page.evaluate((to) => { map.view = { ...map.view, zoom: to }; map.told.length = 0; map.draw(); }, zoom);
    // Before the renderer has faded anything, and once it rests. Where two tiles meet it begins anew.
    for (const when of ['at once', 'at rest']) {
      if (when === 'at rest') await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
      const lengths = (await runs()).map(({ length }) => length);
      const right = lengths.filter((length) => Math.abs(length - 20) <= 1.5).length;
      assert.ok(lengths.length >= 6 && right >= lengths.length - 2, `zoom ${zoom} ${when}: ${lengths}`);
    }
  }
});

await check('a map at rest is not drawn, and one that moves is', async (page) => {
  for (const path of ['/tiles.json', '/style.json', '/linked.json']) {
    await page.evaluate((address) => { globalThis.map = show(address); }, `${own}${path}`);
    await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
    await sleep(1000);
    const before = await page.evaluate(() => clears);
    await sleep(2000);
    assert.equal(await page.evaluate(() => clears), before, `${path} is drawn on and on`);
    await page.evaluate(() => { map.view = { ...map.view, longitude: 13.41 }; map.ask(); });
    await sleep(300);
    assert.ok(await page.evaluate(() => clears) > before);
    await page.evaluate(() => map.close());
  }
});

await check('a page has more maps than a browser has contexts, and each can be moved', async (page) => {
  const lost = [];
  page.on('console', (message) => { if (/context/i.test(message.text())) lost.push(message.text()); });
  const count = 20;
  await page.evaluate(([address, many]) => { globalThis.all = Array.from({ length: many }, (_, index) => show(address, undefined, { longitude: 13.4 + index * 0.0005 })); }, [`${own}/tiles.json`, count]);
  await waitFor(page, () => all.every((one) => one.told.some(({ state }) => state === 'idle')), 120000);
  const seen = await page.evaluate(() => all.map(colors));
  assert.ok(seen.every((many) => many > 20), `colors: ${seen}`);
  assert.ok((await page.evaluate(() => [...all[0].maps._open.values()].filter(({ _map }) => _map).length)) <= RENDERERS);
  // The first gave way long ago.
  await page.evaluate(() => { all[0].picture = undefined; all[0].view = { ...all[0].view, zoom: 14 }; all[0].ask(); });
  await waitFor(page, () => all[0].picture && colors(all[0]) > 20);
  // Another look reaches those too that have no renderer.
  await page.evaluate(() => { all.forEach((one) => { one.picture = undefined; one.maps.dress({ map: one.number, language: 'en', isDark: true, isStill: true }); }); });
  await waitFor(page, () => all.every(({ picture }) => picture?.getImageData(100, 199, 1, 1).data[0] < 128), 120000);
  assert.ok((await page.evaluate(() => all.flatMap((one) => one.told.map(({ state }) => state)))).every((state) => state !== 'failed' && state !== 'partial'));
  assert.deepEqual(lost, []);
});

await check('a map whose context the browser takes away comes back', async (page) => {
  await page.evaluate((address) => { globalThis.map = show(address); }, `${own}/tiles.json`);
  await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
  await page.evaluate(() => { map.told.length = 0; map.picture = undefined; [...map.maps._open.values()][0]._map.getCanvas().getContext('webgl2').getExtension('WEBGL_lose_context').loseContext(); });
  await waitFor(page, () => map.picture && colors(map) > 20);
});

await check('a server that has no tile at all has no map, and one that has some has one', async (page) => {
  tiles.answer.tiles = 404;
  for (const path of ['/tiles.json', '/linked.json']) {
    await page.evaluate((address) => { globalThis.map = show(address); }, `${own}${path}`);
    await waitFor(page, () => map.told.some(({ state, reason }) => state === 'partial' && reason === 'refused'), 10000);
    tiles.answer.tiles = 200;
    await waitFor(page, () => map.told.at(-1).state !== 'partial' && map.told.some(({ state }) => state === 'whole'), 10000);
    await page.evaluate(() => map.close());
    tiles.answer.tiles = 404;
  }
  tiles.answer.tiles = 200;
  // Some way off there is nothing.
  await page.evaluate((address) => { globalThis.map = show(address); }, `${own}/tiles.json`);
  await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
  tiles.answer.tiles = 404;
  await page.evaluate(() => { map.told.length = 0; map.view = { ...map.view, longitude: 13.9 }; map.draw(); });
  await waitFor(page, () => map.told.some(({ state }) => state === 'idle'));
  assert.ok((await told(page)).every(({ state }) => state !== 'partial'));
});

await check('a source that does not answer is slow, and then nobody is there', async (page) => {
  tiles.answer.isMute = true;
  await page.evaluate((address) => { globalThis.map = show(address); }, `${own}/tiles.json`);
  await waitFor(page, () => map.told.some(({ state }) => state === 'slow'), 6000);
  await waitFor(page, () => map.told.some(({ state, reason }) => state === 'failed' && reason === 'offline'), 25000);
  tiles.answer.isMute = false;
  await waitFor(page, () => map.told.some(({ state }) => state === 'ready'), 15000);
  await page.evaluate(() => map.close());
  tiles.answer.tilesAreMute = true;
  await page.evaluate((address) => { globalThis.map = show(address); }, `${own}/tiles.json`);
  await waitFor(page, () => map.told.some(({ state }) => state === 'slow'), 8000);
  await waitFor(page, () => map.told.some(({ state, reason }) => state === 'partial' && reason === 'offline'), 25000);
});

await check('why there is no map is told as it is', async (page) => {
  const why = async (address) => {
    await page.evaluate((one) => { globalThis.map = show(one); }, address);
    await waitFor(page, () => map.told.some(({ state }) => state === 'failed' || state === 'partial'), 10000);
    await page.evaluate(() => map.close());
    const { state, reason } = (await told(page)).findLast((event) => event.reason);
    return `${state} ${reason}`;
  };
  assert.equal(await why('http://'), 'failed address');
  assert.equal(await why('tiles:town'), 'failed address');
  assert.equal(await why('http://127.0.0.1:9/tiles.json'), 'failed offline');
  assert.equal(await why(`${own}/nothing.json`), 'failed refused');
  await page.route('**/*.pbf', (route) => route.abort('connectionrefused'));
  assert.equal(await why(`${own}/tiles.json`), 'partial offline');
  await page.unroute('**/*.pbf');
  tiles.answer.tiles = 500;
  assert.equal(await why(`${own}/tiles.json`), 'partial refused');
  tiles.answer.tiles = 200;
  // The style came, and what it names did not: that is asked for again as well.
  await page.route('**/named.json', (route) => route.abort('connectionrefused'));
  await page.evaluate((address) => { globalThis.map = show(address); }, `${own}/linked.json`);
  await waitFor(page, () => map.told.some(({ state, reason }) => state === 'partial' && reason === 'offline'), 10000);
  await page.unroute('**/named.json');
  await waitFor(page, () => map.told.some(({ state }) => state === 'credits') && map.told.some(({ state }) => state === 'whole'), 15000);
});

await browser.close();
for (const server of [site, tiles.server]) { server.closeAllConnections(); server.close(); }
console.log(failed === 0 ? 'All checks passed.' : `${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
