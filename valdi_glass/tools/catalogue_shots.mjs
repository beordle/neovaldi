// Screenshots of the gallery's component catalogue, category by category, in the theme the
// gallery opens with, on a dark system and on a light one, at a phone's size, a narrow phone's and the wide
// layout's. It exits with 1 if the page logs an error at any point (a duplicate key, for one,
// throws at render and shows nowhere else), if it could not get where a picture is taken, or if
// a viewport ends with fewer pictures than its two walks must take.
//
//   node tools/catalogue_shots.mjs <baseUrl> <outDir> [query]
//
//   baseUrl  where web/ is served, e.g. http://localhost:8792 (tools/serve_webgpu.py)
//   outDir   where the screenshots go, named <viewport>-<theme>-<step>.png
//   query    the page's query string. Defaults to "debug", as in tools/visual/shots.js.
//
// The page is one canvas. Its controls are found by their accessible names in the page's
// accessibility mirror (tools/visual/smoke_lib.mjs) and tapped where the mirror says they are,
// and every tap is checked: the catalogue's switch, each category and the theme must be the
// selected one afterwards. Nothing here mirrors the layout's numbers, so a layout change does
// not send the taps somewhere else unnoticed.
//
// The phone sizes are driven by a finger. A mouse left where it clicked hovers what is under
// it, and the hover would be in every picture; in the wide layout it is parked in a corner.
import fs from 'node:fs';
import { DESKTOP, PHONE, Session, launchBrowser, sleep } from './visual/smoke_lib.mjs';

const [url, out, query = 'debug'] = process.argv.slice(2);
if (!url || !out) {
  console.error('usage: node tools/catalogue_shots.mjs <baseUrl> <outDir> [query]');
  process.exit(2);
}
fs.mkdirSync(out, { recursive: true });

const VIEWPORTS = [PHONE, { name: 'narrow', width: 320, height: 700, touch: true }, DESKTOP];
/** The catalogue's category index: the six layers of components, then the index of everything else. */
const CATEGORIES = [
  ['surface', '表面'],
  ['button', '按钮'],
  ['input', '输入'],
  ['navigation', '导航'],
  ['content', '内容'],
  ['container', '容器'],
  ['index', '索引'],
];
/** What the layouts call the way into the catalogue. */
const NAMES = {
  phone: { open: ['控件', '组件目录'] },
  desktop: { open: ['组件目录'] },
};
/** The catalogue's filter field: on screen only while the catalogue is. */
const FILTER_FIELD = '按名字筛选组件';

const errors = [];
const browser = await launchBrowser();
/** Pictures taken so far. A walk takes one of each category and at least one of the list. */
let pictures = 0;
const PICTURES_PER_WALK = CATEGORIES.length + 1;

/** Waits for the picture to stop changing, writes it to `name`.png and returns it. */
async function settle(session, name) {
  const shot = await session.settle(name, { everyMs: 1500 });
  if (!shot.settled) {
    errors.push(`UNSETTLED ${name}`);
  }
  pictures++;
  console.log(name);
  return shot;
}

/** Taps the control called `name` and checks that it is then the selected one. */
async function select(session, name) {
  await session.tap(name);
  await session.waitFor(async () => (await session.find(name)).selected, 15000, 300, `${name} to be selected`);
}

/** Every category from its top, then the whole list a screenful at a time, so that nothing in it goes unseen. */
async function walk(session, prefix) {
  for (const [id, label] of CATEGORIES) {
    await select(session, label);
    await settle(session, `${prefix}-${CATEGORIES.findIndex(category => category[0] === id)}-${id}`);
  }
  await select(session, CATEGORIES[0][1]);
  // The list is as wide as the category index, and runs from under it to the dock, or to the
  // window's edge.
  const first = await session.find(CATEGORIES[0][1]);
  const last = await session.find(CATEGORIES[CATEGORIES.length - 1][1]);
  const top = first.y + first.h + 8;
  const dock = (await session.all('材质面板'))[0];
  const bottom = dock ? dock.y - 12 : session.viewport.height - 24;
  // At the edge of the list, clear of the specimens that scroll by themselves: the wheel over the
  // table would go down its five thousand rows.
  const point = { x: first.x + 2, y: (top + bottom) / 2 };
  const step = Math.max(120, Math.round((bottom - top) * 0.8));
  let previous = await settle(session, `${prefix}-scroll-00`);
  // The list ends where a scroll changes nothing. 80 screenfuls is far more than it has.
  for (let n = 1; n < 80; n++) {
    await session.wheel(point.x, point.y, step);
    await sleep(1200);
    const current = await settle(session, `${prefix}-scroll-${String(n).padStart(2, '0')}`);
    if (current.png.equals(previous.png)) {
      break;
    }
    previous = current;
  }
}

for (const viewport of VIEWPORTS) {
  const session = await Session.open(browser, url, viewport, { outDir: out, query });
  const names = viewport.name === 'desktop' ? NAMES.desktop : NAMES.phone;
  const picturesBefore = pictures;
  try {
    for (const name of names.open) {
      await select(session, name);
    }
    // The switch being selected is not the page being there.
    await session.waitFor(() => session.has(FILTER_FIELD), 15000, 300, 'the catalogue page');
    // The gallery follows the system's appearance.
    await session.page.emulateMedia({ colorScheme: 'dark' });
    await sleep(1000);
    await walk(session, `${viewport.name}-dark`);
    await session.page.emulateMedia({ colorScheme: 'light' });
    await sleep(1000);
    await walk(session, `${viewport.name}-light`);
  } catch (error) {
    errors.push(`${viewport.name}: ${String(error.message ?? error)}`);
    await session.shot(`${viewport.name}-FAILED`).catch(() => {});
  }
  if (pictures - picturesBefore < 2 * PICTURES_PER_WALK) {
    errors.push(`${viewport.name}: ${pictures - picturesBefore} pictures taken, at least ${2 * PICTURES_PER_WALK} expected`);
  }
  errors.push(...session.badLogs().map(line => `${viewport.name}: ${line}`));
  await session.close();
}

await browser.close();
if (errors.length > 0) {
  console.error(`catalogue_shots: ${errors.length} error(s)`);
  for (const error of errors.slice(0, 40)) {
    console.error(`  ${error}`);
  }
  process.exit(1);
}
console.log(`catalogue_shots: OK, ${pictures} pictures, no errors; screenshots in ${out}`);
