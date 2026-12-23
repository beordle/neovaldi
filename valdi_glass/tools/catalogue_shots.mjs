// Screenshots of the gallery's component catalogue, category by category, in the theme the
// gallery opens with and in the light one, at a phone's size, a narrow phone's and the wide
// layout's. It exits with 1 if the page logs an error at any point: a duplicate key, for one,
// throws at render and shows nowhere else.
//
//   node tools/catalogue_shots.mjs <baseUrl> <outDir> [query]
//
//   baseUrl  where web/ is served, e.g. http://localhost:8792 (tools/serve_webgpu.py)
//   outDir   where the screenshots go, named <viewport>-<theme>-<step>.png
//   query    the page's query string. Defaults to "debug", as in tools/visual/shots.js.
//
// The page is one canvas, so the script clicks at coordinates. They are computed below from the
// layout's own numbers (GLASS_METRICS, gallery/Chrome.tsx, gallery/LayoutInsets.ts,
// gallery/Dock.tsx, pages/DesktopGallery.tsx, catalogue/CataloguePage.tsx). If one of those
// changes, the function that mirrors it here has to change with it; a screenshot that shows the
// wrong page says so at a glance.
//
// CATALOGUE_CONTENT_TOP overrides the top inset of the phone layout (42 where the host reports
// no safe area).
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'node:fs';

const [url, out, query = 'debug'] = process.argv.slice(2);
if (!url || !out) {
  console.error('usage: node tools/catalogue_shots.mjs <baseUrl> <outDir> [query]');
  process.exit(2);
}
fs.mkdirSync(out, { recursive: true });

const CHROMIUM_ARGS = [
  '--enable-unsafe-webgpu',
  '--enable-features=Vulkan,WebGPU',
  '--use-vulkan=swiftshader',
  '--use-angle=swiftshader',
  '--ignore-gpu-blocklist',
];
const VIEWPORTS = [
  { name: 'phone', width: 393, height: 852 },
  { name: 'narrow', width: 320, height: 700 },
  { name: 'desktop', width: 1100, height: 720 },
];
/** The catalogue's category index: the six layers of components, then the index of everything else. */
const CATEGORIES = ['surface', 'button', 'input', 'navigation', 'content', 'container', 'index'];
/** The header's theme selector has the gallery's seven themes and the custom one; the light one is the third. */
const THEME_COUNT = 8;
const LIGHT_THEME = 2;

// --- The layout's numbers ---
const PAGE_MARGIN = 16;
const CONTENT_TOP = Number(process.env.CATALOGUE_CONTENT_TOP ?? 42);
const SEGMENTED_INSET = 3;
const GAP = 8;
const CARD_GAP = 12;
const COMPACT = 36;
const MENU_ROW = 40;
const TEXT_FIELD = 50;
const CAPTION = 16;

/** Centre of segment `index` of `count` in a segmented control from `left`, `width` wide. */
const segmentX = (left, width, index, count) => left + SEGMENTED_INSET + ((index + 0.5) * (width - SEGMENTED_INSET * 2)) / count;

/** Where to click and where the list is, in the phone layout. */
function phoneLayout({ width, height }) {
  const content = width - PAGE_MARGIN * 2;
  const themeTop = CONTENT_TOP + 40 + GAP; // the title row
  const switchTop = themeTop + MENU_ROW + CARD_GAP; // GALLERY_HEADER_HEIGHT
  const indexTop = switchTop + COMPACT + CARD_GAP + CAPTION + GAP + TEXT_FIELD + GAP;
  const listTop = indexTop + COMPACT + GAP;
  // The dock: the tab bar (254 wide at most), 6, a 44 point button, 6, another; centred.
  const barWidth = Math.min(254, content - 100);
  const barLeft = PAGE_MARGIN + (content - barWidth - 100) / 2;
  const dockTop = height - 18 - 56;
  return {
    open: [
      // The controls tab, then "组件目录" on the switch under the header.
      { x: segmentX(barLeft, barWidth, 1, 5), y: dockTop + 28 },
      { x: segmentX(PAGE_MARGIN, content, 1, 2), y: switchTop + COMPACT / 2 },
    ],
    lightTheme: { x: segmentX(PAGE_MARGIN, content, LIGHT_THEME, THEME_COUNT), y: themeTop + MENU_ROW / 2 },
    category: index => ({ x: segmentX(PAGE_MARGIN, content, index, CATEGORIES.length), y: indexTop + COMPACT / 2 }),
    list: { x: width / 2, top: listTop, bottom: dockTop - CARD_GAP },
  };
}

/** The same in the wide layout: a 232 point sidebar, then the pane. */
function desktopLayout({ width, height }) {
  const sidebarLeft = 16 + 20; // the root's padding, the sidebar's
  const sidebarContent = 232 - 40;
  const paneSwitchTop = 16 + 20 + 28 + 4 + 16 + 18; // the sidebar's title and subtitle
  const themesTop = paneSwitchTop + COMPACT + CARD_GAP;
  const paneLeft = 16 + 232 + 18 + 8;
  const paneWidth = Math.min(720, width - paneLeft - 8 - 16);
  const paneTop = 16 + 8 + 34 + 4 + 16 + 18; // the pane's title and subtitle
  const indexTop = paneTop + CAPTION + GAP + TEXT_FIELD + GAP;
  return {
    open: [{ x: segmentX(sidebarLeft, sidebarContent, 1, 2), y: paneSwitchTop + COMPACT / 2 }],
    // The sidebar's theme rows are 40 high with 4 between them.
    lightTheme: { x: sidebarLeft + sidebarContent / 2, y: themesTop + LIGHT_THEME * (MENU_ROW + 4) + MENU_ROW / 2 },
    category: index => ({ x: segmentX(paneLeft, paneWidth, index, CATEGORIES.length), y: indexTop + COMPACT / 2 }),
    list: { x: paneLeft + paneWidth / 2, top: indexTop + COMPACT + GAP, bottom: height - 16 - 8 },
  };
}

const errors = [];
const browser = await chromium.launch({ args: CHROMIUM_ARGS });

/** Screenshots 1.5 s apart until two are the same; the last is written to `name`.png and returned. */
async function settle(page, name) {
  let previous = await page.screenshot();
  for (let i = 0; i < 12; i++) {
    await page.waitForTimeout(1500);
    const current = await page.screenshot();
    if (current.equals(previous)) {
      break;
    }
    previous = current;
    if (i === 11) {
      errors.push(`UNSETTLED ${name}`);
    }
  }
  fs.writeFileSync(`${out}/${name}.png`, previous);
  console.log(name);
  return previous;
}

async function click(page, point) {
  await page.mouse.click(point.x, point.y);
  await page.waitForTimeout(2500);
}

/** Every category from its top, then the whole list a screenful at a time, so that nothing in it goes unseen. */
async function walk(page, layout, prefix) {
  for (let index = 0; index < CATEGORIES.length; index++) {
    await click(page, layout.category(index));
    await settle(page, `${prefix}-${index}-${CATEGORIES[index]}`);
  }
  await click(page, layout.category(0));
  const step = Math.max(120, Math.round((layout.list.bottom - layout.list.top) * 0.8));
  await page.mouse.move(layout.list.x, (layout.list.top + layout.list.bottom) / 2);
  let previous = await settle(page, `${prefix}-scroll-00`);
  // The list ends where a scroll changes nothing. 80 screenfuls is far more than it has.
  for (let n = 1; n < 80; n++) {
    await page.mouse.wheel(0, step);
    await page.waitForTimeout(1200);
    const current = await settle(page, `${prefix}-scroll-${String(n).padStart(2, '0')}`);
    if (current.equals(previous)) {
      break;
    }
    previous = current;
  }
}

for (const viewport of VIEWPORTS) {
  const page = await browser.newPage({ viewport: { width: viewport.width, height: viewport.height }, deviceScaleFactor: 1 });
  page.on('console', message => {
    if (message.type() === 'error') {
      errors.push(`${viewport.name}: ${message.text().slice(0, 400)}`);
    }
  });
  page.on('pageerror', error => errors.push(`${viewport.name}: PAGEERR ${String(error).slice(0, 400)}`));
  await page.goto(`${url}/index.html?${query}`);
  await page.addStyleTag({ content: '#telemetry{opacity:0 !important}' });
  await page.waitForTimeout(9000);

  const layout = viewport.name === 'desktop' ? desktopLayout(viewport) : phoneLayout(viewport);
  for (const point of layout.open) {
    await click(page, point);
  }
  await walk(page, layout, `${viewport.name}-default`);
  await click(page, layout.lightTheme);
  await walk(page, layout, `${viewport.name}-light`);
  await page.close();
}

await browser.close();
if (errors.length > 0) {
  console.error(`catalogue_shots: ${errors.length} error(s)`);
  for (const error of errors.slice(0, 40)) {
    console.error(`  ${error}`);
  }
  process.exit(1);
}
console.log(`catalogue_shots: OK, no console errors; screenshots in ${out}`);
