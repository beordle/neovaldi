// The gallery's interaction smoke run: it opens and dismisses every overlay the gallery has, on
// a phone's viewport and on the wide layout's, and exercises the paths that hang on timers and
// lifetimes. It exists because a picture of each page at rest says nothing about a menu that
// throws when it is opened.
//
//   node tools/visual/interaction_smoke.mjs <baseUrl> --out <dir> [--viewport phone|desktop] [--only <text>]
//
//   baseUrl     where web/ is served, e.g. http://localhost:8792 (tools/serve_webgpu.py)
//   --out       where the screenshots go: <viewport>/<group>-<step>-{0-before,1-open,2-closed}.png
//   --viewport  run one viewport only
//   --only      run only the groups whose name contains this text (see GROUPS below)
//
// It exits with 2, having run nothing, if --viewport and --only together leave no step to run:
// a run that checked nothing is not a run that passed. It exits with 1 if any step fails. A step
// fails when
//   - the control it should tap is not on screen under the name the script knows it by,
//   - the tap changes nothing: the overlay's own elements are not in the accessibility mirror
//     afterwards, or the pixels where they are did not change,
//   - what it opened is still there after it was dismissed,
//   - the page logs an error, throws, or logs a line matching BAD_LOG (smoke_lib.mjs) meanwhile.
//
// Controls are found by their accessible names in the page's accessibility mirror, never by a
// coordinate written here; see smoke_lib.mjs. A control without a name fails the step that
// reads every page, and the run ends with a list of every control it saw without one.
//
// Rendering is on SwiftShader and slow, so every check waits for the picture to stop changing
// (two identical screenshots) instead of for a fixed time. The checks of timers read the
// mirror, which costs a few milliseconds, not screenshots, and take their times from the wall
// clock: they need the machine to itself, so do not run two of these at once.
//
// What it does not cover: drags of sliders and sheets, the keyboard and focus order, a real
// input method, and anything that needs a real GPU or a real finger.
import fs from 'node:fs';
import {
  DESKTOP, PHONE, Report, Session, changedShare, checkOpensAndCloses, checkShowsAndGoes, decodePng, launchBrowser, sleep,
} from './smoke_lib.mjs';

const args = process.argv.slice(2);
const option = name => {
  const index = args.indexOf(name);
  return index >= 0 ? args.splice(index, 2)[1] : undefined;
};
const outRoot = option('--out');
const onlyViewport = option('--viewport');
const onlyGroup = option('--only');
// The page's query string: `gpu=webgl2` runs everything on the WebGL compositor.
const query = option('--query') ?? '';
const baseUrl = args[0];
if (!baseUrl || !outRoot) {
  console.error('usage: node tools/visual/interaction_smoke.mjs <baseUrl> --out <dir> [--viewport phone|desktop] [--only <text>] [--query <text>]');
  process.exit(2);
}

/** The controls seen without an accessible name, on any page the run reads. Each is a gap in the gallery's accessibility. */
const unnamedControls = new Set();

const report = new Report();
const browser = await launchBrowser();

/** The star of the merging pills, which opens the material sheet where there is one. */
const STAR = /^星形玻璃/;

/** Taps a tab of the dock or a segment of a segmented control, and checks that it is then the selected one. */
async function select(session, name) {
  await session.tap(name);
  await session.waitFor(async () => (await session.all(name))[0]?.selected, 15000, 300, `${name} to be selected`);
  await session.settle();
}

/** A step that opens something and dismisses it; see checkOpensAndCloses. */
const opens = (name, spec) => [name, (session, id) => checkOpensAndCloses(session, id, spec(session))];
/** A step for something that shows and goes by itself; see checkShowsAndGoes. */
const shows = (name, spec) => [name, (session, id) => checkShowsAndGoes(session, id, spec(session))];

const bottomBand = session => ({ x: 0, y: session.viewport.height - 100, w: session.viewport.width, h: 100 });
const BANNER = /^AirDrop · Liquid Glass 已就绪/;
const SECONDS = ms => `${(ms / 1000).toFixed(1)} s`;

// --- The overlays ---

const MENU_BUTTON = '打开液态菜单';

const PHONE_DOCK = [
  opens('material-sheet', session => ({
    open: () => session.tap('材质面板'),
    expect: ['Apple Glass 材质实验室', '完成'],
    close: () => session.tap('完成'),
  })),
  opens('material-sheet-tap-outside', session => ({
    open: () => session.tap('材质面板'),
    expect: ['Apple Glass 材质实验室'],
    close: () => session.tap('Liquid Glass'),
  })),
  opens('material-sheet-by-star', session => ({
    open: async () => {
      // The star is under the dock until the page is scrolled.
      await session.reveal(STAR);
      await session.tap(STAR);
    },
    expect: ['Apple Glass 材质实验室', '完成'],
    close: () => session.tap('完成'),
    // The page was scrolled to reach the star, so the picture before is not the one to return to.
    region: { x: 0, y: session.viewport.height - 260, w: session.viewport.width, h: 160 },
    sameAfter: false,
  })),
  opens('search', session => ({
    open: () => session.tap('搜索'),
    expect: ['关闭搜索'],
    close: () => session.tap('关闭搜索'),
    region: bottomBand(session),
  })),
];

const PHONE_CONTROLS = [
  opens('popover-menu', session => ({
    open: () => session.tap(MENU_BUTTON),
    expect: ['关闭浮层菜单', '打开材质实验室', '切换至经典主题'],
    close: () => session.tap('关闭浮层菜单'),
  })),
  ['popover-menu-clear-of-the-dock', async (session, id) => {
    const dockTop = Math.min(...(await session.tree()).filter(node => ['控制', '控件', '弹窗', '列表', '互动'].includes(node.name) && node.role === 'radio').map(node => node.y));
    await session.tap(MENU_BUTTON);
    await session.waitFor(() => session.has('关闭浮层菜单'), 15000, 300, 'the popover menu');
    await session.settle(`${id}-open`);
    const items = (await session.tree()).filter(node => ['切换至极光主题', '切换至经典主题', '打开材质实验室', '关闭浮层菜单'].includes(node.name));
    const top = Math.min(...items.map(node => node.y)), bottom = Math.max(...items.map(node => node.y + node.h));
    await session.tap('关闭浮层菜单');
    await session.waitFor(async () => !(await session.has('关闭浮层菜单')), 15000, 300, 'the menu to go');
    await session.settle();
    if (items.length !== 4 || bottom > dockTop || top < 0) {
      throw new Error(`the menu's ${items.length} rows reach from ${top.toFixed(0)} to ${bottom.toFixed(0)}; the dock starts at ${dockTop.toFixed(0)}`);
    }
    return `the menu's rows reach from ${top.toFixed(0)} to ${bottom.toFixed(0)}; the dock starts at ${dockTop.toFixed(0)}`;
  }],
  opens('popover-menu-tap-outside', session => ({
    open: () => session.tap(MENU_BUTTON),
    expect: ['关闭浮层菜单'],
    close: () => session.tap('Liquid Glass'),
  })),
  // The glass looks like the button again well before its spring has come to rest.
  ['popover-menu-again-at-once', async session => {
    const { x, y, w, h } = await session.find(MENU_BUTTON);
    for (let round = 1; round <= 3; round++) {
      await session.tapAt(x + w / 2, y + h / 2);
      await session.waitFor(() => session.has('关闭浮层菜单'), 15000, 50, `the menu to open, round ${round}`);
      await session.settle();
      await session.tap('Liquid Glass');
    }
    await session.settle();
    return 'opened three times, each as soon as it was dismissed';
  }],
  opens('popover-menu-to-sheet', session => ({
    open: async () => {
      await session.tap(MENU_BUTTON);
      await session.waitFor(() => session.has('打开材质实验室'), 15000, 300, 'the popover menu');
      await session.settle();
      await session.tap('打开材质实验室');
    },
    expect: ['Apple Glass 材质实验室', '完成'],
    close: () => session.tap('完成'),
  })),
  opens('popover-menu-tab-switch', session => ({
    open: () => session.tap(MENU_BUTTON),
    expect: ['关闭浮层菜单'],
    // The menu does not outlive the page it was opened over. The dock is under the menu's
    // layer, which takes no touches outside the menu, so the tab is tapped where it is.
    close: async () => {
      const tabs = session.dockTabs;
      await session.tapAt(tabs.modals.x, tabs.modals.y);
      await session.settle();
      await session.tapAt(tabs.controls.x, tabs.controls.y);
      await session.waitFor(() => session.has(MENU_BUTTON), 15000, 300, 'the controls tab to come back');
    },
  })),
  opens('dock-minimize', session => ({
    open: () => session.tap(/^Dock 收缩/),
    expect: [/^Dock 收缩 已最小化/],
    close: () => session.tap(/^Dock 收缩/),
    region: bottomBand(session),
  })),
];

const PHONE_MODALS = [
  opens('alert', session => ({
    open: () => session.tap(/^液态弹窗/),
    expect: ['应用 Liquid Glass 材质？', '取消', '确认启用'],
    close: () => session.tap('取消'),
  })),
  shows('alert-confirm-to-banner', session => ({
    open: async () => {
      await session.tap(/^液态弹窗/);
      await session.waitFor(() => session.has('确认启用'), 15000, 300, 'the alert');
      await session.settle();
      await session.tap('确认启用');
    },
    expect: [/^演示：已确认启用材质/],
  })),
  shows('banner', session => ({
    open: () => session.tap(/^顶部灵动横幅/),
    expect: [BANNER],
  })),
  // The card and the banner itself take it away before it goes by itself, after 6 s.
  ...[['banner-by-card', /^顶部灵动横幅/], ['banner-by-tap', BANNER]].map(([name, dismiss]) => [name, async session => {
    await session.tap(/^顶部灵动横幅/);
    await session.waitFor(() => session.has(BANNER), 5000, 50, 'the banner to show');
    const shownAt = Date.now();
    await sleep(1200);
    await session.tap(dismiss);
    await session.waitFor(async () => !(await session.has(BANNER)), 3000, 50, 'the banner to go');
    const stayed = Date.now() - shownAt;
    if (stayed > 5500) throw new Error(`the banner went after ${SECONDS(stayed)}, which it does by itself`);
    return `the banner went ${SECONDS(stayed)} after it showed`;
  }]),
  opens('action-sheet', session => ({
    open: () => session.tap(/^操作表/),
    expect: ['Liquid Glass 渲染操作', '取消'],
    close: () => session.tap('取消'),
  })),
  opens('context-menu', session => ({
    open: () => session.tap(/^聚焦菜单/),
    expect: ['Tahoe 26 光线追踪预览', '关闭聚焦预览'],
    close: () => session.tap('关闭聚焦预览'),
  })),
  opens('nav-push', session => ({
    open: () => session.tap(/^导航推入/),
    expect: ['NavigationStack 详情', '返回'],
    close: () => session.tap('返回'),
  })),
];

const PHONE_LIST = [
  opens('date-picker', session => ({
    open: () => session.tap(/^DatePicker/),
    expect: [/^2026 年 12 月/, '完成'],
    close: () => session.tap('完成'),
  })),
  opens('pull-menu', session => ({
    open: () => session.tap(/^Menu · 下拉菜单/),
    expect: ['SwiftUI.Menu 声场选项', '清零徽标'],
    close: () => session.tap('Liquid Glass'),
  })),
  opens('swipe-row-actions', session => ({
    open: () => session.tap('滑'),
    expect: ['归档', '置顶'],
    close: () => session.tap('收起'),
  })),
  shows('archive-toast', session => ({
    open: async () => {
      await session.tap('滑');
      await session.waitFor(() => session.has('归档'), 15000, 300, 'the row to open');
      await session.settle();
      await session.tap('归档');
    },
    expect: ['已归档 1 条消息'],
  })),
];

/** The overlays the catalogue's GlassOverlay specimen opens: the gallery's own, presented through CatalogueActions. */
const CATALOGUE_OVERLAYS = (() => {
  // The list scrolls under a header; an opener is brought clear of it and of the dock first.
  const opener = (session, name) => async () => {
    const reach = session.viewport.touch ? { top: 330, bottom: 700 } : { top: 250, bottom: 680 };
    await session.tap(await session.reveal(name, reach));
  };
  return [
    opens('alert', session => ({
      open: opener(session, '打开提示框'),
      expect: ['应用 Liquid Glass 材质？', '确认启用'],
      close: () => session.tap('取消'),
    })),
    opens('material-sheet', session => ({
      open: opener(session, '打开材质面板'),
      expect: ['Apple Glass 材质实验室', '完成'],
      close: () => session.tap('完成'),
    })),
    opens('action-sheet', session => ({
      open: opener(session, '打开操作列表'),
      expect: ['Liquid Glass 渲染操作'],
      close: () => session.tap('取消'),
    })),
    opens('nav-push', session => ({
      open: opener(session, '打开推入页'),
      expect: ['NavigationStack 详情', '返回'],
      close: () => session.tap('返回'),
    })),
    opens('pull-menu', session => ({
      open: opener(session, '打开下拉菜单'),
      expect: ['SwiftUI.Menu 声场选项', '清零徽标'],
      close: () => session.tap(session.viewport.touch ? 'Liquid Glass' : 'Valdi TSX'),
    })),
    opens('popover-menu', session => ({
      open: opener(session, '目录样品：打开菜单'),
      expect: ['收藏', '收起菜单'],
      close: () => session.tap('收起菜单'),
      // The button is in another section, so the page was scrolled to reach it.
      sameAfter: false,
    })),
    shows('banner', session => ({
      open: opener(session, '打开横幅'),
      expect: [BANNER],
    })),
    shows('toast', session => ({
      open: opener(session, '打开提示条'),
      expect: ['组件目录：这是一条提示'],
    })),
  ];
})();

// --- The paths that hang on timers and lifetimes ---

/** How long the undo toast stays (UNDO_TOAST_DURATION_MS in TahoeGlassApp.tsx). */
const TOAST_MS = 4000;
const TOAST = '已清空输入框内容';

/** Waits for the toast to be there or not, and returns when that was, on this machine's clock. */
async function toastIs(session, there, withinMs) {
  await session.waitFor(async () => (await session.has(TOAST)) === there, withinMs, 80, `the toast to ${there ? 'show' : 'go'}`);
  return Date.now();
}

const UNDO_TOAST = [
  ['undo-dismisses-and-stays-dismissed', async (session, id) => {
    const text = (await session.find('文本输入')).value;
    await session.tap('清空');
    const shownAt = await toastIs(session, true, 3000);
    await session.waitFor(() => session.has('撤销'), 3000, 80, 'the undo button');
    await session.shot(`${id}-1-toast`);
    if ((await session.find('文本输入')).value !== '') {
      throw new Error('the field was not cleared');
    }
    await sleep(Math.max(0, shownAt + 1000 - Date.now()));
    await session.tap('撤销');
    const undoneAt = await toastIs(session, false, 1500);
    const restored = (await session.find('文本输入')).value;
    if (restored !== text) {
      throw new Error(`undo did not restore the text: "${restored}" in place of "${text}"`);
    }
    // A second toast, raised while the first one's four seconds would still be running: if
    // undo left that wait alive, it closes this toast about 1.5 s after it showed.
    await sleep(Math.max(0, shownAt + 2500 - Date.now()));
    await session.tap('清空');
    const secondAt = await toastIs(session, true, 3000);
    const secondGoneAt = await toastIs(session, false, TOAST_MS + 3000);
    const stayed = secondGoneAt - secondAt;
    await session.shot(`${id}-2-after`);
    if (stayed < TOAST_MS - 700) {
      throw new Error(`the toast shown after an undo went after ${SECONDS(stayed)}: the undone toast's wait was still running`);
    }
    return `undo took the toast away ${SECONDS(undoneAt - shownAt)} after it showed and restored "${restored}"; the next toast, shown 1.5 s later, stayed ${SECONDS(stayed)}`;
  }],
  ['dismisses-itself', async (session, id) => {
    await session.tap('清空');
    const shownAt = await toastIs(session, true, 3000);
    await session.shot(`${id}-1-toast`);
    const stayed = (await toastIs(session, false, TOAST_MS + 3000)) - shownAt;
    if (stayed < TOAST_MS - 700 || stayed > TOAST_MS + 1500) {
      throw new Error(`the toast stayed ${SECONDS(stayed)}, not about ${SECONDS(TOAST_MS)}`);
    }
    return `stayed ${SECONDS(stayed)}`;
  }],
  ['shown-again-stays-its-whole-time-again', async session => {
    await session.tap('清空');
    const firstAt = await toastIs(session, true, 3000);
    await sleep(Math.max(0, firstAt + 2000 - Date.now()));
    await session.tap('清空');
    const againAt = Date.now();
    const goneAt = await toastIs(session, false, TOAST_MS + 3000);
    if (goneAt - againAt < TOAST_MS - 700) {
      throw new Error(`the toast went ${SECONDS(goneAt - againAt)} after it was shown again (${SECONDS(goneAt - firstAt)} after the first time): its time did not start over`);
    }
    return `shown again after ${SECONDS(againAt - firstAt)}, it went ${SECONDS(goneAt - againAt)} after that`;
  }],
];

const REFRESH_CARD = /^下拉水滴拉断刷新/;
const REFRESHING = '液态水滴刷新中…';

/** How many refreshes the exhibit has counted, or undefined while one runs. */
async function refreshCount(session) {
  const label = (await session.all(/^refreshable · 已刷新 \d+ 次$/))[0];
  return label ? Number(label.name.match(/(\d+) 次/)[1]) : undefined;
}

async function startRefresh(session) {
  // From rest: the card is still springing back for a moment after a refresh has counted.
  await session.settle();
  await session.tap(REFRESH_CARD);
  await session.waitFor(() => session.has(REFRESHING), 3000, 50, 'the refresh to start');
}

const PULL_TO_REFRESH = [
  ['refresh-runs-and-counts', async (session, id) => {
    const before = await refreshCount(session);
    await startRefresh(session);
    await session.shot(`${id}-1-refreshing`);
    await session.waitFor(async () => (await refreshCount(session)) === before + 1, 6000, 80, `the count to reach ${before + 1}`);
    return `count ${before} → ${before + 1}`;
  }],
  ['refresh-while-on-another-tab', async session => {
    const before = await refreshCount(session);
    await startRefresh(session);
    await session.tap('控制');
    await sleep(2500);
    await select(session, '互动');
    const after = await refreshCount(session);
    if (after === undefined) {
      throw new Error('a refresh is still in progress after 2.5 s on another tab');
    }
    await startRefresh(session);
    await session.waitFor(async () => (await refreshCount(session)) === after + 1, 6000, 80, 'the next refresh to count');
    return `the page is kept while away: count ${before} → ${after} on return, and the next refresh counted`;
  }],
  ['refresh-cut-short-by-a-layout-change', async (session, id) => {
    const before = await refreshCount(session);
    await startRefresh(session);
    // The wide layout has no such page: the exhibit is destroyed with its refresh running.
    await session.page.setViewportSize({ width: DESKTOP.width, height: DESKTOP.height });
    await session.waitFor(() => session.has('Valdi TSX'), 15000, 200, 'the wide layout');
    // Longer than the refresh: what it left behind would have run by now.
    await sleep(2500);
    await session.shot(`${id}-1-wide`);
    await session.page.setViewportSize({ width: session.viewport.width, height: session.viewport.height });
    await session.waitFor(() => session.has(REFRESH_CARD), 15000, 200, 'the phone layout with the interactive tab');
    await session.settle(`${id}-2-back`);
    if (await session.has(REFRESHING)) {
      throw new Error('a refresh is in progress after the exhibit was made again');
    }
    const after = await refreshCount(session);
    if (after !== before) {
      throw new Error(`the count is ${after} after a refresh that was cut short at ${before}`);
    }
    await startRefresh(session);
    await session.waitFor(async () => (await refreshCount(session)) === before + 1, 6000, 80, 'the next refresh to count');
    return `back with no refresh running and the count still ${before}; the next refresh counted`;
  }],
];

const STAR_PULSE_MS = 140;

/** Records the width of the star in the mirror, frame by frame, and when each tap ended. */
function watchStar(session) {
  return session.page.evaluate(() => {
    const mirror = document.getElementById('accessibility');
    const star = () => {
      const elements = [...mirror.children];
      return elements[elements.findIndex(el => el.getAttribute('aria-label') === '拉断液桥') + 1];
    };
    window.__star = { widths: [], taps: [] };
    const sample = () => {
      const width = parseFloat(star()?.style.width ?? '0');
      const widths = window.__star.widths;
      if (widths.length === 0 || widths[widths.length - 1][1] !== width) {
        widths.push([performance.now(), width]);
      }
      requestAnimationFrame(sample);
    };
    sample();
    document.getElementById('gpu-canvas').addEventListener('pointerup', () => window.__star.taps.push(performance.now()), true);
  });
}

/** What watchStar has recorded since the last call: { taps, swollenAt, restedAt, swells }. */
async function starRecord(session) {
  const { widths, taps } = await session.page.evaluate(() => {
    const record = window.__star;
    window.__star = { widths: record.widths.slice(-1), taps: [] };
    return record;
  });
  const rest = widths[0][1];
  const swollen = widths.filter(([, width], index) => index > 0 && width > rest && widths[index - 1][1] <= rest);
  const rested = widths.filter(([, width], index) => index > 0 && width <= rest && widths[index - 1][1] > rest);
  return { taps, swells: swollen.length, swollenAt: swollen[0]?.[0], restedAt: rested[rested.length - 1]?.[0], rested: rested.length };
}

/** The star is in the last card of the page, and no dock covers the bottom of the desktop's. */
const revealStar = session => session.reveal(STAR, { bottom: session.viewport.height - 40 });

const MERGE_PILLS = [
  ['star-pulse-ends', async session => {
    const star = await revealStar(session);
    await watchStar(session);
    await session.tap(star);
    await sleep(2000);
    const record = await starRecord(session);
    if (record.swells !== 1 || record.rested !== 1) {
      throw new Error(`the star swelled ${record.swells} time(s) and came back ${record.rested} time(s) after one tap`);
    }
    const lasted = record.restedAt - record.taps[0];
    if (lasted < STAR_PULSE_MS - 60 || lasted > STAR_PULSE_MS + 700) {
      throw new Error(`the star came back ${lasted.toFixed(0)} ms after the tap, not about ${STAR_PULSE_MS} ms`);
    }
    return `the star (70 → 84 points) came back ${lasted.toFixed(0)} ms after the tap`;
  }],
  ['star-pulse-restarts', async session => {
    const star = await revealStar(session);
    const x = star.x + star.w / 2, y = star.y + star.h / 2;
    await session.page.mouse.click(x, y);
    await sleep(70);
    await session.page.mouse.click(x, y);
    await session.parkMouse();
    await sleep(2000);
    const record = await starRecord(session);
    if (record.taps.length !== 2) {
      throw new Error(`${record.taps.length} taps reached the page, not 2`);
    }
    const apart = record.taps[1] - record.taps[0];
    if (apart >= STAR_PULSE_MS - 20) {
      throw new Error(`the taps reached the page ${apart.toFixed(0)} ms apart, too far for the second to land inside the first pulse`);
    }
    const afterSecond = record.restedAt - record.taps[1];
    if (record.rested !== 1 || afterSecond < STAR_PULSE_MS - 30) {
      throw new Error(`the star came back ${record.rested} time(s), the last ${afterSecond.toFixed(0)} ms after the second tap: the first tap's wait cut the pulse short`);
    }
    return `taps ${apart.toFixed(0)} ms apart; the star came back once, ${afterSecond.toFixed(0)} ms after the second`;
  }],
];

const THEME_PICTURE = [
  ['chosen-picture-makes-the-theme', async session => {
    const choose = async file => {
      const [chooser] = await Promise.all([
        session.page.waitForEvent('filechooser', { timeout: 5000 }), session.tap('选图取色')]);
      await chooser.setFiles(file);
    };
    const chosen = { name: 'icon.png', mimeType: 'image/png', buffer: fs.readFileSync(new URL('../../web/icons/icon-192.png', import.meta.url)) };
    await choose(chosen);
    await session.find(/^取自「我的图片」/);
    if (!(await session.find('取色：我的图片')).selected) {
      throw new Error('the chosen picture is not marked as the one the theme is of');
    }
    await choose({ ...chosen, buffer: Buffer.from('not a picture') });
    await session.find(/^读不出「我的图片」/);
    await session.tap('取色：山林');
    await session.find(/^取自「山林」/);
    return 'a chosen picture gave its colours, an unreadable file was said to be one, and a sample worked after it';
  }],
];

/**
 * Deferred building. The mirror follows the engine's tree, so what is built out of sight is in
 * it without a frame that changes the picture, and a count touches nothing.
 */
async function builtCount(session, spec) {
  return spec.count(await session.tree());
}

/**
 * Counts what is built every 5 s until the count is `enough`, or has stopped growing, or
 * `forMs` have passed. Returns every count taken. Building is one place a frame, and a frame
 * on SwiftShader is slow (slower still on a busy machine), so a long list takes minutes: the
 * steps ask that building goes on, not that it finishes.
 */
async function countUntilBuilt(session, spec, { enough = Infinity, forMs = 90000 } = {}) {
  const counts = [];
  for (const start = Date.now(); Date.now() - start < forMs; ) {
    await sleep(5000);
    counts.push(await builtCount(session, spec));
    const [previous, last] = counts.slice(-2);
    if (last >= enough || (counts.length > 1 && last === previous)) {
      break;
    }
  }
  return counts;
}

/** How many places of each viewport's list were built in its first 5 s with nothing touched. */
const builtIdle = {};
/** How many more places have to be built after a release for building to count as going on. */
const RESUMED = 12;

/** The steps for one list of deferred places; `spec` says how to make the list again and how to count what is built. */
const deferredSteps = spec => [
  ['builds-by-itself-while-idle', async (session, id) => {
    await spec.remake(session);
    const early = spec.count(await session.tree());
    // Nothing is touched between the counts, and the picture does not change for what is built out of sight.
    const counts = await countUntilBuilt(session, spec, { forMs: 30000 });
    const built = counts[counts.length - 1];
    await session.shot(`${id}-built`);
    const onScreen = (await session.tree()).filter(node => spec.counts(node) && session.onScreen(node)).length;
    if (counts[0] <= early + 5 || built <= onScreen + 10) {
      throw new Error(`with nothing touched, ${early} were built at the start and then ${counts.join(', ')} (5 s apart); ${onScreen} are on screen`);
    }
    builtIdle[session.viewport.name] = counts[0] - early;
    return `${early} at the start, then ${counts.join(', ')} (5 s apart) with nothing touched; ${onScreen} of them on screen`;
  }],
  ['held-pointer-holds-building-back-and-release-resumes', async (session, id) => {
    const idle = builtIdle[session.viewport.name];
    if (!idle) {
      throw new Error('the first step did not find how many are built in 5 s with nothing touched');
    }
    await spec.remake(session);
    const early = spec.count(await session.tree());
    const button = await session.find(spec.holdOn);
    await session.press(button.x + button.w / 2, button.y + button.h / 2);
    await sleep(5000);
    await session.shot(`${id}-1-held`);
    await session.release();
    const held = await builtCount(session, spec);
    const counts = await countUntilBuilt(session, spec, { enough: held + RESUMED });
    // Like for like: the same 5 s from the same start, with a pointer down and without.
    if (held - early > idle / 2) {
      throw new Error(`${held - early} were built in the 5 s ${spec.holdOn} was held down; ${idle} are in 5 s with nothing touched`);
    }
    if (counts[counts.length - 1] < held + RESUMED) {
      throw new Error(`building did not go on after the release: ${held} at the release, then ${counts.join(', ')} (5 s apart)`);
    }
    return `${held - early} built during a 5 s press on ${spec.holdOn} (${idle} in 5 s with nothing touched); ${held} at the release, then ${counts.join(', ')} (5 s apart)`;
  }],
];

const BENCH_ROW = /^(隔空投送与接力|外观与液态材质|显示器与刷新率|调度中心与台前调度|空间音频与声场|隐私与硬件安全)/;
const BENCH = {
  counts: node => BENCH_ROW.test(node.name),
  count: tree => tree.filter(node => BENCH_ROW.test(node.name)).length,
  holdOn: '全部',
  // The other mode destroys the bench; choosing it again makes its rows anew.
  remake: async session => {
    await select(session, '表单与菜单');
    await session.tap(/^访达与监视器/);
  },
};
const DEFERRED_BENCH = [
  ...deferredSteps(BENCH),
  ['mirror-follows-what-is-built-out-of-sight', async (session, id) => {
    await BENCH.remake(session);
    const before = await session.settle(`${id}-0-at-rest`);
    const outOfSight = async () => (await session.tree()).filter(node => BENCH.counts(node) && !session.onScreen(node)).length;
    const first = await outOfSight();
    let last = first;
    // Rows go on being built below the fold: none of them changes a pixel.
    for (let i = 0; i < 8 && last < 40; i++) {
      await sleep(2500);
      last = await outOfSight();
    }
    const same = before.png.equals(await session.page.screenshot());
    if (last < 40) {
      throw new Error(`${last} rows below the fold are in the mirror 20 s after the list was made, with nothing touched (${first} when the picture came to rest)`);
    }
    if (!same) {
      throw new Error('the picture changed while nothing was touched: the step cannot tell a mirror that follows the tree from one that follows the picture');
    }
    return `${last} rows below the fold in the mirror with nothing touched and no pixel changed since the list came to rest`;
  }],
  ['fresh-list-scrolls-under-an-immediate-drag', async session => {
    await select(session, '表单与菜单');
    const segment = await session.find(/^访达与监视器/);
    const x = session.viewport.width / 2;
    const top = (await session.find('Liquid Glass')).y;
    // The list is made by the tap; the finger is down on its lower part two frames later and
    // drags up at once, while the page around the list is still growing to the list's height.
    await session.touchesInPage([
      ['down', segment.x + segment.w / 2, segment.y + segment.h / 2],
      ['up', segment.x + segment.w / 2, segment.y + segment.h / 2],
      ['down', x, 700],
      ...[1, 2, 3, 4, 5].map(i => ['move', x, 700 - 30 * i]),
    ]);
    await sleep(1500);
    const tree = await session.tree();
    const header = tree.find(node => node.name === 'Liquid Glass');
    // The list's first line; its rows are not built while a finger is down.
    const firstLine = tree.find(node => node.name === '访达文稿大纲');
    const filter = tree.find(node => node.name === '全部');
    await session.touchesInPage([['up', x, 550]]);
    await session.settle();
    if (!header || Math.abs(header.y - top) > 1) {
      throw new Error(`the drag moved the page, not the list: the header went from ${top.toFixed(0)} to ${header ? header.y.toFixed(0) : 'out of the mirror'}`);
    }
    if (!firstLine || !filter || firstLine.y > filter.y) {
      throw new Error(`the list did not scroll under the drag: its first line is at ${firstLine?.y.toFixed(0)}, the bar above it at ${filter?.y.toFixed(0)}`);
    }
    return `a drag begun two frames after the list was made scrolled it (first line at ${firstLine.y.toFixed(0)}, above the bar at ${filter.y.toFixed(0)}); the page stayed (header at ${header.y.toFixed(0)})`;
  }],
  ['scrolled-into-view-under-a-finger-is-built', async (session, id) => {
    await BENCH.remake(session);
    // A finger lands on the list at once, so that nothing is built for being due (the step
    // before), then drags the list up and stays down: the rows that come into view have to be
    // built all the same.
    const x = session.viewport.width / 2;
    await session.press(x, 650);
    for (let i = 1; i <= 20; i++) {
      await sleep(40);
      await session.moveTo(x, 650 - 20 * i);
    }
    await sleep(2500);
    const inView = (await session.tree()).filter(node => BENCH.counts(node) && session.onScreen(node));
    await session.shot(`${id}-1-dragged`);
    await session.release();
    if (inView.length < 3) {
      throw new Error(`${inView.length} rows of the list were on screen after it was dragged 400 points up`);
    }
    const counts = await countUntilBuilt(session, BENCH, { enough: inView.length + RESUMED });
    if (counts[counts.length - 1] < inView.length + RESUMED) {
      throw new Error(`building did not go on after the release: ${inView.length} rows were in view, then ${counts.join(', ')} built (5 s apart)`);
    }
    return `${inView.length} rows in view and drawn with the finger still down (first: ${inView[0].name.slice(0, 12)}); after the release ${counts.join(', ')} built (5 s apart)`;
  }],
];

const CATALOGUE = {
  counts: node => node.x > 260 && node.y > 215,
  // Everything in the pane under the catalogue's own header: what its entries have built.
  count: tree => tree.filter(node => node.x > 260 && (node.y > 215 || node.w <= 1)).length,
  holdOn: '表面',
  // The wide layout destroys the catalogue when the exhibits are chosen.
  remake: async session => {
    await select(session, '展馆');
    await session.tap('组件目录');
  },
};

/** Whether the page's <input>, which owns the keyboard while a field is edited, has the focus. */
const isEditing = session => session.page.evaluate(() => document.activeElement?.matches('#text-input, #text-area') ?? false);

const TEXT_FIELD_PHONE = [
  ['accessories-keep-editing', async session => {
    const control = () => session.page.evaluate(() => ({ type: document.activeElement.type, hint: document.activeElement.enterKeyHint }));
    await session.tap('文本输入');
    await session.waitFor(() => isEditing(session), 4000, 100, 'the field to be edited');
    for (const type of ['password', 'text']) {
      await session.tap('密文');
      await session.waitFor(async () => (await control()).type === type, 4000, 100, `the control to become a ${type} one`);
    }
    await session.tap('清空');
    await session.waitFor(async () => (await session.find('文本输入')).value === '', 4000, 100, 'the field to be cleared');
    await session.page.keyboard.type('ok');
    await session.waitFor(async () => (await session.find('文本输入')).value === 'ok', 4000, 100, 'letters typed after clearing to reach the field');
    return 'hiding, showing and clearing the text left the field being edited';
  }],
  ['typing-right-after-a-tap', async session => {
    const { page } = session;
    const field = await session.find('文本输入');
    const before = field.value;
    // The caret of a tap comes with the next frame; frames this late make sure letters come first.
    await page.evaluate(() => {
      const request = window.requestAnimationFrame;
      window.__promptFrames = request;
      window.requestAnimationFrame = work => request.call(window, () => setTimeout(() => work(performance.now()), 400));
    });
    try {
      await session.tapAt(field.x + field.w * 0.6, field.y + field.h / 2);
      await page.keyboard.type('xy', { delay: 700 });
    } finally {
      await page.evaluate(() => { window.requestAnimationFrame = window.__promptFrames; });
    }
    await session.waitFor(async () => (await session.find('文本输入')).value === `${before}xy`, 4000, 100, `the field to hold "${before}xy"`);
    return 'letters typed before the tap had its frame kept their order';
  }],
  ['tab-switch-ends-editing', async (session, id) => {
    await session.tap('文本输入');
    await session.waitFor(() => isEditing(session), 4000, 100, 'the field to be edited');
    await session.page.keyboard.type('ab');
    await session.waitFor(async () => (await session.find('文本输入')).value.endsWith('ab'), 4000, 100, 'the typed letters to reach the field');
    const typed = (await session.find('文本输入')).value;
    await session.shot(`${id}-1-editing`);
    // The dock is not in the way of the keyboard here: no keyboard shows in this browser.
    await session.tap('控制');
    await session.waitFor(async () => !(await isEditing(session)), 4000, 100, 'the editing to end');
    await session.page.keyboard.type('zz');
    await sleep(800);
    await select(session, '互动');
    const after = (await session.find('文本输入')).value;
    if (after !== typed) {
      throw new Error(`the field holds "${after}" after letters typed on another tab; it held "${typed}"`);
    }
    if (await isEditing(session)) {
      throw new Error('the field is being edited again on return');
    }
    return `"${typed}" while editing; editing ended on the tab switch, and letters typed afterwards went nowhere`;
  }],
];

const TEXT_FIELD_DESKTOP = [
  ['field-destroyed-while-edited', async session => {
    await session.tap('按名字筛选组件');
    await session.waitFor(() => isEditing(session), 4000, 100, 'the filter field to be edited');
    await session.page.keyboard.type('Glass');
    await session.waitFor(async () => (await session.find('按名字筛选组件')).value === 'Glass', 4000, 100, 'the typed letters to reach the field');
    // The catalogue, the field with it, is destroyed when the exhibits are chosen.
    await session.tap('展馆');
    await session.waitFor(async () => !(await isEditing(session)), 4000, 100, 'the editing to end');
    await session.page.keyboard.type('zz');
    await sleep(800);
    await select(session, '组件目录');
    const value = (await session.find('按名字筛选组件')).value;
    return `editing ended when the catalogue was destroyed; the field made again holds "${value}"`;
  }],
];

/** The control of the page behind the field being edited: its text, its selection and where it lies. */
const editor = session => session.page.evaluate(() => {
  const el = document.activeElement;
  const { x, y, width: w, height: h } = el.getBoundingClientRect();
  return { id: el.id, value: el.value, start: el.selectionStart, end: el.selectionEnd, x, y, w, h };
});
/** The text offset the engine shows at a point: which part of the text is in sight, and on which line. */
const offsetAt = (session, x, y) =>
  session.page.evaluate(([px, py]) => window.__smokeEngine._neovaldi_text_input_offset_at(px, py), [x, y]);
/** The height of a line of a GlassTextArea: GLASS_METRICS.type.input.height. */
const TEXT_LINE = 22;

async function edit(session, name) {
  await session.tap(await session.reveal(name, REACH));
  await session.waitFor(() => isEditing(session), 4000, 100, `${name} to be edited`);
}

async function selects(session, start, end, what) {
  let last;
  await session.waitFor(async () => {
    last = await editor(session);
    return last.start === start && last.end === end;
  }, 4000, 100, what).catch(error => {
    throw new Error(`${error.message}; ${last.start} to ${last.end} is selected`);
  });
}

async function stopEditing(session) {
  await session.page.keyboard.press('Escape');
  await session.waitFor(async () => !(await isEditing(session)), 4000, 100, 'the editing to end');
}

/**
 * Text that has more than its field shows, and text on several lines. What the engine shows is
 * asked of it (`offsetAt`); whether the caret and the selection are drawn there is for whoever
 * looks at the pictures.
 */
const TEXT_EDITING = [
  ['long-text-on-one-line', async (session, id) => {
    const text = 'The quick brown fox jumps over the lazy dog, then over the fence, then over the river, and then it sleeps until the morning';
    await select(session, '输入');
    await edit(session, '目录样品：文本框');
    await session.page.keyboard.type(text);
    await session.waitFor(async () => (await editor(session)).value === text, 20000, 200, 'the text to be typed');
    await session.settle(`${id}-1-caret-at-the-end`);
    const { x, y, w, h } = await editor(session);
    const middle = y + h / 2;
    const atEnd = await offsetAt(session, x + 2, middle);
    if (atEnd === 0 || (await offsetAt(session, x + w - 2, middle)) !== text.length) {
      throw new Error(`the field shows the text from ${atEnd} to ${await offsetAt(session, x + w - 2, middle)}, not up to its end`);
    }
    await session.page.keyboard.press('Home');
    await selects(session, 0, 0, 'the caret to go to the start');
    await session.settle(`${id}-2-caret-at-the-start`);
    if ((await offsetAt(session, x, middle)) !== 0) {
      throw new Error('the field does not show the start of the text with the caret there');
    }
    await session.press(x + 40, middle);
    for (let i = 1; i <= 12; i++) {
      await session.moveTo(x + 40 + ((w + 60 - 40) * i) / 12, middle);
      await sleep(80);
    }
    await session.shot(`${id}-3-selecting-past-the-edge`);
    const selected = await editor(session);
    await session.release();
    await session.page.keyboard.press('End');
    await selects(session, text.length, text.length, 'the caret to go to the end');
    await stopEditing(session);
    await session.settle(`${id}-4-after-editing`);
    return `at the end the field shows the text from ${atEnd}; a drag past the edge selected ${selected.start} to ${selected.end}`;
  }],
  ['return-types-a-newline', async (session, id) => {
    const area = '目录样品：多行文本框';
    await edit(session, area);
    const before = await editor(session);
    await session.page.keyboard.type('first line');
    await session.page.keyboard.press('Enter');
    await session.page.keyboard.type('second');
    await session.waitFor(async () => (await editor(session)).value === 'first line\nsecond', 6000, 100, 'both lines to be typed');
    await session.settle(`${id}-1-two-lines`);
    const after = await editor(session);
    if (Math.abs(after.h - before.h - TEXT_LINE) > 1) {
      throw new Error(`the area went from ${before.h} to ${after.h} points high with a second line`);
    }
    return `${before.h} points high with one line, ${after.h} with two`;
  }],
  ['tap-on-the-second-line', async (session, id) => {
    const { x, y } = await editor(session);
    await session.tapAt(x + 1, y + TEXT_LINE * 1.5);
    await selects(session, 11, 11, 'the caret to go to the start of the second line');
    await session.settle(`${id}-1-start-of-the-second-line`);
    await session.page.keyboard.press('ArrowUp');
    await selects(session, 0, 0, 'the caret to go up a line');
    await session.page.keyboard.press('End');
    await selects(session, 10, 10, 'the caret to go to the end of the line');
    await session.settle(`${id}-2-end-of-the-first-line`);
    return 'tapped to 11, up to 0, End to 10';
  }],
  ['chinese-text-and-a-selection-over-a-wrap', async (session, id) => {
    const text = '液态玻璃把背后的内容折射进边缘，文字仍然清晰。输入一段没有空格的中文，它应该在字与字之间换行，标点不落在行首，光标跟着走到下一行；再长一些，这个框就会继续长高，直到四行为止，然后开始滚动，光标仍在视野里。最后一句放在这里，看它是不是还看得见。为了在宽的版面里也写满四行，再补上几句话：山高月小，水落石出，清风徐来，水波不兴。';
    await session.page.keyboard.press('ControlOrMeta+a');
    await session.page.keyboard.insertText(text);
    await session.waitFor(async () => (await editor(session)).value === text, 6000, 100, 'the text to be put in');
    await session.settle(`${id}-1-chinese`);
    const { x, y, w } = await editor(session);
    await session.press(x + w * 0.6, y + TEXT_LINE * 0.5);
    for (let i = 1; i <= 6; i++) {
      await session.moveTo(x + w * (0.6 - 0.05 * i), y + TEXT_LINE * (0.5 + i / 6));
      await sleep(80);
    }
    await sleep(500);
    await session.shot(`${id}-2-selected-over-a-wrap`);
    const { start, end } = await editor(session);
    const secondLine = await offsetAt(session, x, y + TEXT_LINE * 1.5);
    await session.release();
    if (!(start < secondLine && secondLine < end)) {
      throw new Error(`${start} to ${end} is selected; the second line on screen starts at ${secondLine}`);
    }
    await stopEditing(session);
    await session.settle(`${id}-3-after-editing`);
    return `${start} to ${end} selected, over the line that starts at ${secondLine}`;
  }],
  ['more-lines-than-shown', async (session, id) => {
    await edit(session, '目录样品：长文本框');
    const length = (await editor(session)).value.length;
    const { x, y } = await editor(session);
    await session.page.keyboard.press('ControlOrMeta+Home');
    await selects(session, 0, 0, 'the caret to go to the start');
    await session.settle(`${id}-1-start`);
    const top = await offsetAt(session, x, y + 2);
    for (let i = 0; i < 12; i++) {
      await session.page.keyboard.press('ArrowDown');
    }
    await selects(session, length, length, 'the caret to go down to the end');
    await session.settle(`${id}-2-end`);
    const scrolled = await offsetAt(session, x, y + 2);
    if (top !== 0 || scrolled <= top) {
      throw new Error(`the text did not scroll to its caret: its first line in sight starts at ${top}, then at ${scrolled}`);
    }
    await stopEditing(session);
    return `the first line in sight starts at ${top}, and at ${scrolled} with the caret at the end (${length})`;
  }],
  ['return-that-sends', async (session, id) => {
    await edit(session, '目录样品：回车发送的文本框');
    await session.page.keyboard.type('hello');
    await session.page.keyboard.press('Enter');
    await session.waitFor(async () => !(await isEditing(session)), 4000, 100, 'the editing to end');
    await session.waitFor(() => session.has(/已发送：hello$/), 4000, 100, 'the text to be sent');
    await session.settle(`${id}-1-sent`);
    return 'return sent the text, typed no newline and ended the editing';
  }],
];

/** What a control says its value is, however its role carries it. */
const said = node => node.valueText || node.value || node.description;

async function saysOf(session, name, wanted) {
  let last = '';
  await session.waitFor(async () => {
    last = said((await session.all(name))[0] ?? {}) ?? '';
    return wanted.test(last);
  }, 6000, 150, `${name} to say ${wanted}`).catch(error => {
    throw new Error(`${error.message}; it says "${last}"`);
  });
}

/** The controls that are worked from the keyboard, in the catalogue of the wide layout. */
const REACH = { top: 260, bottom: 560 };
const KEYBOARD_CONTROLS = [
  ['select-arrows-and-letters', async (session, id) => {
    await select(session, '输入');
    const field = '目录样品：刷新率';
    await session.tap(await session.reveal(field, REACH));
    await session.waitFor(() => session.has(/^240 Hz/), 4000, 100, 'the list to open');
    await session.shot(`${id}-1-open`);
    await session.page.keyboard.press('End');
    await session.page.keyboard.press('Home');
    await session.page.keyboard.press('Enter');
    await session.waitFor(async () => !(await session.has(/^240 Hz/)), 4000, 100, 'the list to close');
    const first = said(await session.find(field));
    const city = '目录样品：城市';
    await session.tap(city);
    await session.waitFor(() => session.has('Athens'), 4000, 100, 'the cities to open');
    await session.page.keyboard.press('ArrowDown');
    await session.page.keyboard.type('Ch');
    await sleep(600);
    await session.shot(`${id}-2-typed`);
    await session.page.keyboard.press('Enter');
    await saysOf(session, city, /Chicago/);
    return `Home and Enter chose "${first}"; typing Ch found Chicago`;
  }],
  ['select-escape-keeps-the-value', async session => {
    const field = '目录样品：刷新率';
    const before = said(await session.find(field));
    await session.tap(field);
    await session.waitFor(() => session.has(/^240 Hz/), 4000, 100, 'the list to open');
    await session.page.keyboard.press('ArrowDown');
    await session.page.keyboard.press('Escape');
    await session.waitFor(async () => !(await session.has(/^240 Hz/)), 4000, 100, 'the list to close');
    await saysOf(session, field, new RegExp(before));
    return `Escape closed the list; the value is still "${before}"`;
  }],
  ['select-focus-goes-with-the-arrows', async (session, id) => {
    const city = '目录样品：城市';
    await session.tap(city);
    await session.waitFor(() => session.has('Athens'), 4000, 100, 'the cities to open');
    // Tab goes to the first row, and Return then presses the row that has the focus.
    await session.page.keyboard.press('Tab');
    await session.page.keyboard.press('ArrowDown');
    await session.page.keyboard.press('ArrowDown');
    await sleep(800);
    await session.shot(`${id}-1-third-row`);
    await session.page.keyboard.press('Enter');
    await saysOf(session, city, /Bangkok/);
    return 'Tab went into the list, the arrows took the focus to the third row, and Enter chose it';
  }],
  ['calendar-crosses-the-year', async (session, id) => {
    const calendar = '目录样品：日期';
    await session.reveal(calendar, REACH);
    // Where it is once the scroll has come to rest.
    await session.settle(`${id}-0-rest`);
    const node = await session.find(calendar);
    // The 31st, which is chosen, in the last of December's five weeks: the grid is one stop, and a day of it takes the focus there.
    await session.tapAt(node.x + (node.w * 3.5) / 7, node.y + (node.h * 4.5) / 5);
    await session.page.keyboard.press('ArrowRight');
    await saysOf(session, calendar, /2027/);
    await session.shot(`${id}-1-next-year`);
    return `one day on from the last of December: ${said(await session.find(calendar))}`;
  }],
  ['table-sorts-and-goes-to-the-end', async (session, id) => {
    await select(session, '内容');
    const table = '目录样品：渲染通道';
    await session.reveal(table, REACH);
    await session.tap('GPU');
    await saysOf(session, 'GPU', /从小到大/);
    await session.tap('GPU');
    await saysOf(session, 'GPU', /从大到小/);
    await session.tap(table);
    const middle = said(await session.find(table));
    await session.page.keyboard.press('End');
    await saysOf(session, table, / 0\.00 ms|\b0\.00/);
    await session.settle(`${id}-1-end`);
    return `sorted both ways; from "${middle}" End went to "${said(await session.find(table))}"`;
  }],
  ['palette-arrows-while-typing', async (session, id) => {
    await select(session, '容器');
    await session.tap(await session.reveal('打开命令面板', { top: 250, bottom: 680 }));
    await session.waitFor(() => isEditing(session), 6000, 100, 'the caret to be in the field');
    await session.page.keyboard.type('主题');
    await session.waitFor(async () => !(await session.has('打开提示框')) || !(await session.has('打开日历')), 4000, 100, 'the list to narrow');
    await sleep(800);
    await session.shot(`${id}-1-typed`);
    await session.page.keyboard.press('ArrowDown');
    await session.page.keyboard.press('ArrowDown');
    await sleep(800);
    await session.shot(`${id}-2-down-twice`);
    if (!(await isEditing(session))) {
      throw new Error('the arrows took the caret out of the field');
    }
    await session.page.keyboard.press('Enter');
    await session.waitFor(async () => !(await session.has('搜索命令')), 6000, 100, 'the palette to close');
    // The third theme. Its row is out of the tree until the frame that draws it anew is done, and a
    // frame in which every colour changes takes seconds on a software renderer.
    await session.waitFor(async () => (await session.all('Abyss')).some(row => row.selected), 20000, 200, 'the third theme to be chosen');
    return 'typed, went down two rows with the caret in the field, and Enter ran the third theme';
  }],
];

/** Reads every page of the gallery, so that the list of controls without a name covers them all. */
const NAMES_PHONE = [
  ['read-every-page', async session => {
    for (const tab of ['控制', '控件', '弹窗', '列表', '互动']) {
      await select(session, tab);
    }
    await select(session, '列表');
    await select(session, '表单与菜单');
    await select(session, '控件');
    await select(session, '组件目录');
    for (const category of ['表面', '按钮', '输入', '导航', '内容', '容器', '索引']) {
      await select(session, category);
    }
    if (session.unnamed.size > 0) {
      throw new Error(`${session.unnamed.size} control(s) without a name: ${[...session.unnamed].join('; ')}`);
    }
    return 'every control on every page has a name';
  }],
];
const NAMES_DESKTOP = [
  ['read-every-page', async session => {
    await select(session, '组件目录');
    for (const category of ['表面', '按钮', '输入', '导航', '内容', '容器', '索引']) {
      await select(session, category);
    }
    await select(session, '展馆');
    if (session.unnamed.size > 0) {
      throw new Error(`${session.unnamed.size} control(s) without a name: ${[...session.unnamed].join('; ')}`);
    }
    return 'every control of both panes has a name';
  }],
];

/**
 * Where a button in the middle of the page is, which scrolls with the page: how far the page
 * has scrolled. The button is the first with a name of its own between the header and the
 * dock, and is remembered, so that every reading is of the same one.
 */
async function pageTop(session) {
  const tree = await session.tree();
  session.pageMarker ??= tree.find(
    node => node.role === 'button' && session.onScreen(node) && node.y > 300 && node.y < 560 && tree.filter(other => other.name === node.name).length === 1,
  )?.name;
  const marker = tree.find(node => node.name === session.pageMarker);
  if (!marker) {
    throw new Error(`no button to tell the page's place by (looked for ${session.pageMarker ?? 'one in the middle of the page'})`);
  }
  return marker.y;
}

/** How far the steps turn the wheel over a page: less than the first page has to scroll. */
const WHEEL_TURN = 80;

/** Turns the wheel over `point` and back, and says how far the header went meanwhile. */
async function wheelMoves(session, point, read = () => pageTop(session), turn = WHEEL_TURN) {
  // What was turned shows once the engine has drawn it and the tree is read anew, which on a busy
  // machine takes seconds: wait for the place it should come to, and report where it is if it does not.
  const comesTo = async target => {
    let at;
    await session
      .waitFor(async () => Math.abs((at = await read()) - target) <= 2, 15000, 150, 'the wheel')
      .catch(() => undefined);
    return at;
  };
  const before = await read();
  await session.wheel(point.x, point.y, turn);
  const after = await comesTo(before - turn);
  await session.wheel(point.x, point.y, -turn);
  return { moved: before - after, back: (await comesTo(before)) - before };
}

/** Turns the wheel over `point`, and fails when what `read` tells the place of goes anywhere. */
async function wheelLeavesStill(session, point, read, where) {
  const before = await read();
  await session.wheel(point.x, point.y, 120);
  await sleep(1500);
  const moved = before - (await read());
  if (!(Math.abs(moved) <= 1)) {
    throw new Error(`a wheel over ${where} moved what is beside it by ${moved.toFixed(0)}`);
  }
}

const WHEEL_PHONE = [
  ['over-a-control-scrolls-the-page', async session => {
    const centre = node => ({ x: node.x + node.w / 2, y: node.y + node.h / 2 });
    // A control of the page, a tab of the dock that floats over the page, and the page's margin.
    const places = [
      ['the theme 深海', centre(await session.find('深海'))],
      ['the dock tab 弹窗', centre(await session.find('弹窗'))],
      ['the search button of the dock', centre(await session.find('搜索'))],
      ['the right margin', { x: session.viewport.width - 4, y: session.viewport.height / 2 }],
    ];
    const moved = [];
    for (const [name, point] of places) {
      const result = await wheelMoves(session, point);
      if (!(Math.abs(result.moved - WHEEL_TURN) <= 2 && Math.abs(result.back) <= 2)) {
        throw new Error(`a wheel of ${WHEEL_TURN} over ${name} moved the page by ${result.moved.toFixed(0)}, and the wheel back left it ${result.back.toFixed(0)} off`);
      }
      moved.push(`${name}: ${result.moved.toFixed(0)}`);
    }
    return `a wheel of ${WHEEL_TURN} moved the page by: ${moved.join(', ')}`;
  }],
  ['over-the-list-alone-scrolls-the-list', async session => {
    await select(session, '列表');
    const rowTop = async () => (await session.tree()).find(node => BENCH.counts(node))?.y;
    // The wheel belongs to what is under the pointer: the bar over the list is beside it, not on it.
    const bar = await session.find('全部');
    await wheelLeavesStill(session, { x: bar.x + bar.w / 2, y: bar.y + bar.h / 2 }, rowTop, 'the bar over the list');
    const middle = { x: session.viewport.width / 2, y: session.viewport.height * 0.7 };
    const { moved, back } = await wheelMoves(session, middle, rowTop, 120);
    if (!(Math.abs(moved - 120) <= 2 && Math.abs(back) <= 2)) {
      throw new Error(`a wheel of 120 over the list moved it by ${moved.toFixed(0)}, and back to ${back.toFixed(0)} from where it was`);
    }
    return `a wheel of 120 over the list moved it by ${moved.toFixed(0)}, and one over the bar above it by nothing`;
  }],
  ['under-a-modal-scrolls-nothing', async session => {
    await select(session, '控制');
    const before = await pageTop(session);
    const dock = await session.find('弹窗');
    await session.tap('材质面板');
    await session.waitFor(() => session.has('完成'), 15000, 300, 'the material sheet');
    await session.settle();
    // Over the scrim, where the page shows through: the sheet is modal and the page stays.
    await session.wheel(session.viewport.width / 2, 60, 120);
    await sleep(1500);
    await session.tap('完成');
    await session.waitFor(async () => !(await session.has('完成')), 15000, 300, 'the sheet to go');
    await session.settle();
    const after = await pageTop(session);
    if (!(Math.abs(after - before) <= 1)) {
      throw new Error(`a wheel over the scrim of the material sheet scrolled the page under it by ${(before - after).toFixed(0)}`);
    }
    return `the page stayed at ${after.toFixed(0)} under the material sheet (dock tab at ${dock.y.toFixed(0)})`;
  }],
];
const WHEEL_DESKTOP = [
  ['over-the-catalogue-alone-scrolls-the-catalogue', async session => {
    // The exhibits fit the pane; the catalogue is the list that has somewhere to go.
    await select(session, '组件目录');
    const theme = await session.find('Moss');
    // The first thing in the list with a name of its own: where it is says how far the list has scrolled.
    const tree = await session.tree();
    const marker = tree.find(node => node.x > 260 && node.y > 215 && session.onScreen(node) && tree.filter(other => other.name === node.name).length === 1);
    const top = async () => (await session.tree()).find(node => node.name === marker.name)?.y;
    await wheelLeavesStill(session, { x: theme.x + theme.w / 2, y: theme.y + theme.h / 2 }, top, "the sidebar's theme Moss");
    const { moved, back } = await wheelMoves(session, { x: marker.x + marker.w / 2, y: 450 }, top);
    if (!(Math.abs(moved - WHEEL_TURN) <= 2 && Math.abs(back) <= 2)) {
      throw new Error(`a wheel of ${WHEEL_TURN} over the catalogue moved it by ${moved.toFixed(0)} (told by ${marker.name.slice(0, 16)}), and back to ${back.toFixed(0)} from where it was`);
    }
    return `a wheel of ${WHEEL_TURN} over the catalogue moved it by ${moved.toFixed(0)}, and one over the sidebar by nothing`;
  }],
];

// --- The run ---

/** Where the dock's tabs are, for the one step that taps them while an overlay hides them from the mirror. */
async function rememberDock(session) {
  const centre = node => ({ x: node.x + node.w / 2, y: node.y + node.h / 2 });
  session.dockTabs = { controls: centre(await session.find('控件')), modals: centre(await session.find('弹窗')) };
}

const toCatalogue = {
  phone: async session => {
    await select(session, '控件');
    await select(session, '组件目录');
    await select(session, '容器');
  },
  desktop: async session => {
    await select(session, '组件目录');
    await select(session, '容器');
  },
};

// --- The density of the screen ---

/**
 * The page's density changed under the running engine, as when a window is dragged to another
 * display, and changed back. The canvas must follow at once, and what is left at the end must be
 * the very picture of the start: whatever kept its old density, text that was not measured again
 * or an edge that was not put back on a pixel, shows there.
 */
const DENSITY = [
  ['changes-while-running-and-back', async (session, id) => {
    const { width, height } = session.viewport;
    // Straight from the browser: a screenshot of the page object's puts its own density back.
    const picture = async name => {
      const capture = async () => Buffer.from((await session.cdp.send('Page.captureScreenshot', { format: 'png' })).data, 'base64');
      let previous = await capture();
      for (let attempt = 0; attempt < 20; attempt++) {
        await sleep(1200);
        const current = await capture();
        const same = current.equals(previous);
        previous = current;
        if (same) break;
      }
      fs.writeFileSync(`${session.outDir}/${id}-${name}.png`, previous);
      return decodePng(previous);
    };
    const showAt = async (deviceScaleFactor, canvasWidth) => {
      await session.cdp.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor, mobile: false });
      await session.waitFor(
        async () => (await session.page.evaluate(() => document.getElementById('gpu-canvas').width)) === canvasWidth,
        10000, 300, `a canvas ${canvasWidth} pixels wide at density ${deviceScaleFactor}`);
    };
    await showAt(2, width * 2);
    const before = await picture('0-before');
    const namesBefore = (await session.tree()).map(node => node.name).join('|');
    await showAt(3, width * 3);
    const denser = await picture('1-denser');
    await showAt(2, width * 2);
    const after = await picture('2-back');
    const share = changedShare(before, after);
    if (share > 0) {
      throw new Error(`${(share * 100).toFixed(2)}% of the picture is not what it was before the density changed and came back`);
    }
    if ((await session.tree()).map(node => node.name).join('|') !== namesBefore) {
      throw new Error('the page does not have the elements it had');
    }
    return `drawn at ${denser.width} by ${denser.height} pixels in between, and the same picture after`;
  }],
];

/**
 * The groups of each viewport: a name, how to get from a newly loaded page to where its steps
 * start, and the steps. Each group has a page of its own, and a step that fails gets the
 * steps after it a new one, so that what one leaves open does not fail the rest.
 */
const GROUPS = {
  phone: [
    { name: 'dock', enter: async () => {}, steps: PHONE_DOCK },
    { name: 'controls', enter: async session => { await rememberDock(session); await select(session, '控件'); }, steps: PHONE_CONTROLS },
    { name: 'modals', enter: session => select(session, '弹窗'), steps: PHONE_MODALS },
    { name: 'list', enter: async session => { await select(session, '列表'); await select(session, '表单与菜单'); }, steps: PHONE_LIST },
    { name: 'catalogue', enter: toCatalogue.phone, steps: CATALOGUE_OVERLAYS },
    { name: 'undo-toast', enter: session => select(session, '互动'), steps: UNDO_TOAST },
    { name: 'refresh', enter: session => select(session, '互动'), steps: PULL_TO_REFRESH },
    { name: 'text-field', enter: session => select(session, '互动'), steps: TEXT_FIELD_PHONE },
    { name: 'deferred', enter: session => select(session, '列表'), steps: DEFERRED_BENCH },
    { name: 'names', enter: async () => {}, steps: NAMES_PHONE },
    { name: 'wheel', enter: async () => {}, steps: WHEEL_PHONE },
    { name: 'density', enter: async () => {}, steps: DENSITY },
    { name: 'theme-picture', enter: async () => {}, steps: THEME_PICTURE },
  ],
  desktop: [
    { name: 'catalogue', enter: toCatalogue.desktop, steps: CATALOGUE_OVERLAYS },
    { name: 'merge-pills', enter: async () => {}, steps: MERGE_PILLS },
    { name: 'deferred', enter: async () => {}, steps: deferredSteps(CATALOGUE) },
    { name: 'text-field', enter: session => select(session, '组件目录'), steps: TEXT_FIELD_DESKTOP },
    { name: 'text-editing', enter: session => select(session, '组件目录'), steps: TEXT_EDITING },
    { name: 'keyboard', enter: session => select(session, '组件目录'), steps: KEYBOARD_CONTROLS },
    { name: 'names', enter: async () => {}, steps: NAMES_DESKTOP },
    { name: 'wheel', enter: async () => {}, steps: WHEEL_DESKTOP },
    { name: 'theme-picture', enter: async () => {}, steps: THEME_PICTURE },
  ],
};

/** What --viewport and --only leave of GROUPS: each viewport with the groups of it that run. */
const selected = [PHONE, DESKTOP]
  .filter(viewport => !onlyViewport || onlyViewport === viewport.name)
  .map(viewport => ({ viewport, groups: GROUPS[viewport.name].filter(group => !onlyGroup || group.name.includes(onlyGroup)) }))
  .filter(({ groups }) => groups.length > 0);
const selectedSteps = selected.reduce((sum, { groups }) => sum + groups.reduce((n, group) => n + group.steps.length, 0), 0);
if (selectedSteps === 0) {
  const asked = [onlyViewport && `--viewport ${onlyViewport}`, onlyGroup && `--only ${onlyGroup}`].filter(Boolean).join(' ');
  console.error(`interaction_smoke: ${asked || 'the run'} selects no step, so nothing would be checked. What there is:`);
  for (const [viewportName, groups] of Object.entries(GROUPS)) {
    console.error(`  --viewport ${viewportName}`);
    for (const group of groups) {
      console.error(`    --only ${group.name}: ${group.steps.map(([stepName]) => stepName).join(', ')}`);
    }
  }
  await browser.close();
  process.exit(2);
}

const started = Date.now();
for (const { viewport, groups } of selected) {
  const outDir = `${outRoot}/${viewport.name}`;
  fs.mkdirSync(outDir, { recursive: true });
  for (const group of groups) {
    const logs = [];
    let session;
    const closeSession = async () => {
      if (session) {
        session.unnamed.forEach(control => unnamedControls.add(control));
        logs.push(...session.logs.map(entry => `${entry.type}: ${entry.text}`));
        await session.close().catch(() => {});
        session = undefined;
      }
    };
    for (const [stepName, body] of group.steps) {
      const id = `${group.name}-${stepName}`;
      if (!session) {
        try {
          session = await Session.open(browser, baseUrl, viewport, { outDir, query });
          const mark = session.logs.length;
          await group.enter(session);
          const bad = session.badLogs(mark);
          if (bad.length > 0) {
            throw new Error(`the page logged: ${bad.slice(0, 3).join(' || ')}`);
          }
        } catch (error) {
          // The page did not load, or the place the steps start from could not be reached.
          report.add(viewport.name, group.name, `${stepName} (getting there)`, 'FAIL', String(error.message ?? error));
          await session?.shot(`${id}-setup-FAILED`).catch(() => {});
          await closeSession();
          continue;
        }
      }
      const passed = await report.step(session, group.name, stepName, id, () => body(session, id));
      if (!passed) {
        await closeSession();
      }
    }
    await closeSession();
    fs.writeFileSync(`${outDir}/${group.name}-console.log`, logs.join('\n'));
  }
}
await browser.close();

// Every selected step has a row, passed or failed; fewer means steps were dropped on the way.
if (report.rows.length < selectedSteps) {
  report.add('-', '-', 'every selected step ran', 'FAIL', `${report.rows.length} of ${selectedSteps} steps have a result`);
}
report.print();
console.log(`\nControls seen without an accessible name: ${unnamedControls.size === 0 ? 'none' : ''}`);
for (const control of unnamedControls) {
  console.log(`  - ${control}`);
}
console.log(`\ninteraction_smoke: ${report.failed.length === 0 ? 'OK' : 'FAILED'} in ${Math.round((Date.now() - started) / 1000)} s; screenshots in ${outRoot}`);
process.exit(report.failed.length === 0 ? 0 : 1);
