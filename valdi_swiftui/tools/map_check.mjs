// Moves the demo's map with fingers and a wheel, and looks at what is on it and whose it is. Its page is the demo's `--gallery map`, and its map a small
// world of our own (map_tiles.mjs) that this script serves: it asks nobody else for tiles, and shows that a page may have its maps from anywhere.
//
//   node valdi_swiftui/tools/map_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   REAL=1    looks at the source that a page has if it names none, OpenFreeMap, too: only with a network
import { decodePng } from '../../valdi_glass/tools/visual/smoke_lib.mjs';
import { tileNumber } from '../../valdi_glass/web/page_map_file.mjs';
import { Checks } from './gallery_checks.mjs';
import { serve } from './map_tiles.mjs';

const checks = new Checks('map_check.mjs', 'map');
const { step, shot, shows } = checks;
const tiles = await serve(0, tileNumber);
const wait = (is, what, patience = 60000) => checks.session.waitFor(is, patience, 100, what);
const pause = (ms) => new Promise((done) => { setTimeout(done, ms); });
const same = (is, what) => { if (!is) throw new Error(what); };
let requests;

/** A browser whose page names this map in `neovaldi-map`, as the page of an app may. */
async function open(map, more = {}) {
  requests = [];
  await checks.open([], ['geolocation', 'local-network-access'], 'chromium', undefined, { scale: 2, drawsOnlyWhenAsked: true, ...more, prepare: async (page) => {
    page.on('request', (request) => requests.push(request.url()));
    // The service worker would answer for the page.
    await page.route('**/index.html*', async (route) => {
      const answer = await route.fetch();
      await route.fulfill({ response: answer, body: (await answer.text()).replace(/(<meta name="neovaldi-map" content=")[^"]*/, `$1${map}`) });
    });
    await more.before?.(page);
  } });
}
const local = (path) => `http://127.0.0.1:${tiles.port}${path}`;
const press = (name) => checks.session.tap(name);
/** What the demo says of the camera: latitude, longitude, meters, heading, pitch and how often it came to rest. */
async function camera() {
  const line = (await checks.names()).find((name) => /rested \d+$/.test(name));
  const [latitude, longitude, distance, heading, pitch, rested] = line.replaceAll(',', '').match(/-?\d+(\.\d+)?/g).map(Number);
  return { latitude, longitude, distance, heading, pitch, rested };
}
async function moved(run, patience) {
  const before = await camera();
  await run();
  await wait(async () => (await camera()).rested !== before.rested, 'the camera to come to rest', patience);
  return [before, await camera()];
}
const touch = (type, points) => checks.session.cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
async function fingers(...steps) {
  await touch('touchStart', steps[0]);
  for (const [index, to] of steps.slice(1).entries()) {
    for (let part = 1; part <= 6; part += 1) {
      await touch('touchMove', to.map(([x, y], finger) => [0, 1].map((axis) => steps[index][finger][axis] + (([x, y][axis] - steps[index][finger][axis]) * part) / 6)));
      await pause(40);
    }
  }
  await pause(150);
  await touch('touchEnd', []);
}
/** The middles of the spots of each of these colors on the screen, in points, in one picture. */
async function spots(...colors) {
  await checks.session.draw();
  const { width, height, pixels } = decodePng(await checks.session.page.screenshot());
  const depth = pixels.length / width / height;
  const scale = width / checks.session.viewport.width;
  const [from, to] = [130 * scale, 740 * scale];
  return colors.map((is) => {
    const found = [];
    for (let y = from; y < to; y += 1) for (let x = 0; x < width; x += 1) {
      const at = (y * width + x) * depth;
      if (!is(pixels[at], pixels[at + 1], pixels[at + 2])) continue;
      let spot = found.find((one) => Math.abs(one.x / one.count - x) < 16 * scale && Math.abs(one.y / one.count - y) < 16 * scale);
      if (!spot) found.push(spot = { x: 0, y: 0, count: 0 });
      spot.x += x; spot.y += y; spot.count += 1;
    }
    return found.filter(({ count }) => count > 10).map((spot) => [(spot.x / spot.count + 0.5) / scale, (spot.y / spot.count + 0.5) / scale]).sort((a, b) => a[0] - b[0]);
  });
}

await open(local('/tiles.json'));
await step('a map comes from where the page says, with whose it is', async () => {
  await shows('Testland Survey', 60000);
  await shows('rested');
  await wait(() => tiles.asked.some((path) => path.endsWith('.pbf')), 'tiles to be asked for');
  same(!requests.some((url) => /openfreemap/.test(url)), 'the page asked another source');
  same((await checks.names()).every((name) => !name.includes('script')), 'the source wrote into the page');
  for (const name of ['Square', 'Museum', 'Harbor', 'Café', 'My Location', '3D Map']) if (!(await checks.names()).some((one) => one.includes(name))) throw new Error(`no ${name}: ${await checks.names()}`);
  await pause(1500);
  await shot('1 places');
});
await step('a finger takes the map along, and it goes on when it leaves', async () => {
  const [before, after] = await moved(() => checks.session.drag(200, 500, 200, 400, { steps: 5, stepMs: 30 }));
  same(after.latitude < before.latitude && Math.abs(after.longitude - before.longitude) < 0.001, `went from ${JSON.stringify(before)} to ${JSON.stringify(after)}`);
  same(after.distance === before.distance, 'its scale changed');
});
await step('two fingers bring it nearer, turn it and lean it', async () => {
  await press('All');
  await pause(1500);
  let [before, after] = await moved(() => fingers([[150, 400], [250, 400]], [[100, 400], [300, 400]]));
  same(Math.abs(before.distance / after.distance - 2) < 0.3, `${before.distance} m became ${after.distance} m`);
  [before, after] = await moved(() => fingers([[100, 400], [300, 400]], [[200, 300], [200, 500]]));
  same(after.heading > 180 && after.heading < 340, `turned to ${after.heading}°`);
  await shows(/Compass/);
  [before, after] = await moved(() => fingers([[150, 480], [250, 480]], [[150, 420], [250, 420]]));
  same(after.pitch > 20, `leans by ${after.pitch}°`);
  await pause(1000);
  await shot('2 leaning');
});
await step('a wheel brings nearer what is under it, and does not scroll the page', async () => {
  await press('All');
  await pause(1500);
  const [before, after] = await moved(() => checks.session.wheel(200, 400, -300));
  same(after.distance < before.distance * 0.7, `${before.distance} m became ${after.distance} m`);
});
await step('the camera flies where the app sends it', async () => {
  const [, after] = await moved(() => press('Fly'), 90000);
  same(Math.abs(after.latitude - 52.524) < 0.0002 && Math.abs(after.longitude - 13.412) < 0.0002 && after.pitch === 55 && after.heading === 30, JSON.stringify(after));
  await pause(1500);
  await shot('3 flown');
});
await step('marks and places of the map are chosen by a tap', async () => {
  await press('All');
  await pause(2500);
  await press((await checks.session.all('Museum')).at(-1));
  await shows('Chosen: Museum');
  await pause(500);
  await shot('4 chosen');
});
await step('without a finger the map is moved and its marks are chosen too', async () => {
  await press('All');
  await pause(1500);
  const { page } = checks.session;
  const focus = () => page.evaluate(() => { let at = document.activeElement; while (at?.shadowRoot?.activeElement) at = at.shadowRoot.activeElement; return `${at?.getAttribute('aria-label') ?? at?.textContent ?? ''}`; });
  const reached = [];
  const tabTo = async (name) => {
    for (let turn = 0; turn < 40; turn += 1) {
      await page.keyboard.press('Tab');
      await checks.session.draw();
      reached.push(await focus());
      if (reached.at(-1).startsWith(name)) return;
    }
    throw new Error(`Tab never came to ${name}: ${reached.join(' | ')}`);
  };
  await tabTo('Map');
  let [before, after] = await moved(() => page.keyboard.press('ArrowUp'));
  same(after.latitude > before.latitude && Math.abs(after.distance - before.distance) < 10, `the arrow led from ${JSON.stringify(before)} to ${JSON.stringify(after)}`);
  [before, after] = await moved(() => page.keyboard.press('+'));
  same(Math.abs(before.distance / after.distance - 2) < 0.05, `${before.distance} m became ${after.distance} m`);
  await press('All');
  await pause(1500);
  await tabTo('Harbor');
  await page.keyboard.press('Enter');
  await shows('Chosen: Harbor');
});
await step('the user is shown when they ask for it', async () => {
  await checks.session.page.context().setGeolocation({ latitude: 52.5185, longitude: 13.402, accuracy: 30 });
  // Where they are has the same name, once it is known.
  await moved(async () => checks.session.tap((await checks.session.all('My Location')).find(({ role }) => role === 'button')), 90000);
  await pause(1500);
  const { latitude, longitude } = await camera();
  same(Math.abs(latitude - 52.5185) < 0.0005 && Math.abs(longitude - 13.402) < 0.0005, `${latitude} ${longitude}`);
  await shot('5 user');
});
await step('the older Map and MKMapView are the same map', async () => {
  await press('Older');
  await shows(/Spans 0.02/);
  await pause(1500);
  await shot('6 older');
  await press('View');
  await shows('Testland Survey', 60000);
  await pause(2500);
  await press((await checks.session.all('Square')).at(-1));
  await shows('A sight');
  await pause(500);
  await shot('7 view');
});

await open(local('/map.pmtiles'), { locale: 'zh-CN', colorScheme: 'dark', before: (page) => page.emulateMedia({ colorScheme: 'dark' }) });
await step('one file is a map too, in the language and the light of the user', async () => {
  await shows('Testland Survey', 60000);
  same(requests.some((url) => url.endsWith('/map.pmtiles')) && !tiles.asked.slice(-1)[0].endsWith('.pbf'), 'it was not read');
  await pause(2500);
  await shot('8 file, dark, Chinese');
});

await open(local('/style.json'));
await step('what lies on the map is where the map has it, while it moves too', async () => {
  await press('Spots');
  await shows('Touched nowhere');
  await pause(2500);
  const compare = async (when) => {
    const [ours, theirs] = await spots((r, g, b) => r < 60 && g > 220 && b > 220, (r, g, b) => r > 220 && g < 60 && b > 220);
    same(ours.length === 3 && theirs.length === 3, `${when}: ${ours.length} and ${theirs.length} spots`);
    const far = Math.max(...ours.map(([x, y], index) => Math.hypot(x - theirs[index][0], y - theirs[index][1])));
    same(far < 0.75, `${when}: ${far} points apart`);
    return far;
  };
  const apart = [await compare('at rest')];
  await shot('9 spots');
  await press('Tilt');
  await pause(2000);
  apart.push(await compare('leaning'));
  await checks.session.press(200, 500);
  for (let part = 1; part <= 5; part += 1) {
    await checks.session.moveTo(200 + part * 9, 500 - part * 9);
    apart.push(await compare('under a finger'));
  }
  await checks.session.release();
  console.log(`      at most ${Math.max(...apart).toFixed(2)} points apart`);
});

tiles.answer.status = 503;
await open(local('/tiles.json'));
await step('a source that refuses is no map, and the app says so', async () => {
  await shows(/Map Did Not Load/);
  await shot('10 refused');
  checks.session.logs.length = 0;
  tiles.answer.status = 200;
  await shows('Testland Survey', 30000);
  checks.session.logs.length = 0;
});
await step('a map that loses the network keeps what it has', async () => {
  await pause(1500);
  await checks.session.page.context().setOffline(true);
  await checks.session.wheel(200, 400, 1500);
  await shows(/Part of the map did not load/);
  await shot('11 offline');
  await checks.session.page.context().setOffline(false);
  await wait(async () => !(await checks.names()).some((name) => /Part of the map did not load/.test(name)), 'the notice to go');
  checks.session.logs.length = 0;
});

if (process.env.REAL) {
  await open('', { locale: 'zh-CN' });
  await step('without a source of its own the page asks OpenFreeMap', async () => {
    await shows('OpenStreetMap', 40000);
    same(requests.some((url) => url.startsWith('https://tiles.openfreemap.org/')), 'nobody was asked');
    await pause(6000);
    await shot('12 OpenFreeMap');
    await press('Fly');
    await pause(9000);
    await shot('13 OpenFreeMap, houses');
  });
}

checks.gallery = 'controls';
await open(local('/tiles.json'));
await step('a page without a map loads nothing for one', async () => {
  same(!requests.some((url) => /maplibre|tiles\.json|openfreemap/.test(url)), 'it did');
});
tiles.server.close();
await checks.end();
