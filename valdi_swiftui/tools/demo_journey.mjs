// Uses the demo as a person would, in a browser: adds a job, ticks one off, opens the menu, the
// alert and the sheet, turns the toggle and drags the slider. What it checks is what a screen
// reader is told, which comes from the same elements as the picture.
//
//   node valdi_swiftui/tools/demo_journey.mjs <baseUrl> --out <dir> [--only <pattern>]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshots go
//   --only    the steps whose name matches; a step may need the ones before it
import fs from 'node:fs';
import { PHONE, Session, decodePng, launchBrowser, sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const at = args.indexOf('--out');
const outDir = at >= 0 ? args.splice(at, 2)[1] : undefined;
const onlyAt = args.indexOf('--only');
const only = onlyAt >= 0 ? new RegExp(args.splice(onlyAt, 2)[1]) : undefined;
if (!args[0] || !outDir) {
  console.error('usage: node demo_journey.mjs <baseUrl> --out <dir> [--only <pattern>]');
  process.exit(2);
}
fs.mkdirSync(outDir, { recursive: true });

const browser = await launchBrowser();
const session = await Session.open(browser, args[0], { ...PHONE, locale: 'zh-CN' }, { outDir, settleName: '0-start', frameMs: 50 });
let failed = 0;

const names = async () => (await session.tree()).map(node => node.name || node.value);
const shows = (text, ms = 8000) =>
  session.waitFor(async () => (await names()).some(name => name.includes(text)), ms, 200, `"${text}" to show`);
const isGone = (text, ms = 8000) =>
  session.waitFor(async () => !(await names()).some(name => name.includes(text)), ms, 200, `"${text}" to go`);
// What still moves is caught by a touch, not tapped. A software renderer takes most of a second for
// a frame, so one reading like the last does not mean much.
async function comesToRest(name) {
  let last = null, same = 0;
  await session.waitFor(async () => {
    const now = await session.find(name, { index: 0 });
    same = last !== null && last.x === now.x && last.y === now.y ? same + 1 : 0;
    last = now;
    return same === 3;
  }, 30000, 700, `"${name}" to come to rest`);
  return last;
}
const picture = name => session.page.screenshot({ path: `${outDir}/${name}.png` });

async function step(name, run) {
  if (only && !only.test(name)) return;
  try {
    await run();
    await sleep(600);
    await picture(name);
    const bad = session.badLogs();
    if (bad.length > 0) throw new Error(`the page logged: ${bad[0]}`);
    console.log(`ok    ${name}`);
  } catch (error) {
    failed += 1;
    await picture(`${name}-failed`).catch(() => {});
    console.log(`FAIL  ${name}: ${String(error.message).slice(0, 600)}`);
  }
}

await step('1-add-a-job', async () => {
  await session.tap('新任务的名字');
  await sleep(600);
  await session.page.keyboard.type('花瓶');
  await sleep(600);
  await session.tap('添加');
  await shows('花瓶');
  await shows('共 3 个，完成 0 个');
});
await step('2-remove-a-job', async () => {
  await session.tap('删除', { index: 0 });
  await isGone('齿轮盒');
  await shows('共 2 个');
});
await step('3-count-copies', async () => {
  await session.tap('×1', { index: 0 });
  await shows('×2');
});
await step('4-pick-in-a-menu', async () => {
  const material = async () => (await session.all('材料')).find(node => node.role === 'button');
  await session.waitFor(async () => (await material())?.givenValue === 'PLA', 8000, 200, 'the menu to say what is chosen');
  await session.tap(await material());
  await session.tap('PETG');
  await isGone('TPU');
  await session.waitFor(async () => (await material())?.givenValue === 'PETG', 8000, 200, 'the menu to say what was chosen');
});
await step('5-pick-a-segment', async () => {
  await session.tap('精细');
  await session.waitFor(async () => (await session.all('精细'))[0]?.selected, 8000, 200, 'the segment to be chosen');
});
await step('6-drag-the-slider', async () => {
  const before = await session.find(/^第 \d+ 层/);
  const slider = (await session.tree()).find(node => node.role === 'slider');
  if (!slider) throw new Error('no slider');
  await session.press(slider.x + slider.w * 0.4, slider.y + slider.h / 2);
  for (const part of [0.5, 0.65, 0.8, 0.9]) {
    await session.moveTo(slider.x + slider.w * part, slider.y + slider.h / 2);
    await sleep(120);
  }
  await session.release();
  await session.waitFor(async () => (await session.all(/^第 \d+ 层/)).some(node => node.name !== before.name), 8000, 200, 'the layer to change');
});
await step('7-hide-the-preview', async () => {
  await session.tap('显示层预览', { index: 1 }).catch(() => session.tap('显示层预览'));
  await isGone('第 ');
});
await step('8-open-and-close-the-sheet', async () => {
  await session.tap({ id: 'about' });
  await shows('NeoValdi');
  await sleep(1200);
  await picture('8-sheet');
  const { width, height, channels, pixels } = decodePng(await session.page.screenshot());
  let magenta = 0;
  for (let i = 0; i < pixels.length; i += channels) if (pixels[i] > 240 && pixels[i + 1] < 15 && pixels[i + 2] > 240) magenta += 1;
  // A sheet that floats is drawn smaller, by its distance of 8 points from either side. The pixels at the picture's edges are not all magenta.
  const scale = 1 - 16 / PHONE.width;
  const share = magenta / (width * height), wanted = ((60 * scale - 1) * (30 * scale - 1)) / (PHONE.width * PHONE.height);
  if (Math.abs(share / wanted - 1) > 0.05) throw new Error(`the picture takes ${share} of the screen, not ${wanted}`);
  await session.tap('完成');
  await isGone('NeoValdi');
});
await step('9-clear-by-the-alert', async () => {
  await session.tap('清空');
  await shows('个任务会被删除');
  await sleep(800);
  await picture('9-alert');
  const buttons = await session.all('清空');
  await session.tap(buttons[buttons.length - 1]);
  await shows('共 0 个');
});

await step('10-the-other-tab', async () => {
  await session.tap('文件');
  await shows('底座.stl');
  await isGone('共 0 个');
});
await step('11-swipe-to-delete', async () => {
  const row = await session.find(/^底座/);
  const y = row.y + row.h / 2;
  // Not all of the way: let go of there, the row opens by itself.
  await session.drag(330, y, 265, y);
  const button = await comesToRest('删除');
  if (Math.abs(button.x + button.w - 377) > 1) throw new Error(`the row stands open by ${393 - button.x}`);
  await picture('11-swiped');
  await session.tap('删除', { index: 0 });
  await isGone('底座');
});
await step('12-import-a-file', async () => {
  const [chooser] = await Promise.all([session.page.waitForEvent('filechooser', { timeout: 8000 }), session.tap('导入')]);
  await chooser.setFiles([{ name: '齿轮.stl', mimeType: 'model/stl', buffer: Buffer.alloc(684) }]);
  await shows('齿轮.stl');
  await shows('684 字节');
});
await step('13-export-the-list', async () => {
  const isTheList = (name, content) => {
    if (name !== 'files.txt' || content !== '外壳.3mf\n齿轮.stl') throw new Error(`${name}: ${content}`);
  };
  // Where the browser lets a page save where the user chooses. The dialog itself is the system's, which no script reaches.
  await session.page.evaluate(() => {
    globalThis.genuineSavePicker = globalThis.showSaveFilePicker;
    globalThis.saved = [];
    globalThis.showSaveFilePicker = async ({ suggestedName }) => ({ createWritable: async () => ({ write: async (file) => { globalThis.saved.push(suggestedName, await file.text()); }, close: async () => {} }) });
  });
  await session.tap('导出清单');
  await session.page.waitForFunction(() => globalThis.saved.length === 2, null, { timeout: 8000 });
  isTheList(...await session.page.evaluate(() => globalThis.saved));
  // And where it does not.
  await session.page.evaluate(() => { globalThis.showSaveFilePicker = undefined; });
  const [download] = await Promise.all([session.page.waitForEvent('download', { timeout: 8000 }), session.tap('导出清单')]);
  isTheList(download.suggestedFilename(), fs.readFileSync(await download.path(), 'utf8'));
  await session.page.evaluate(() => { globalThis.showSaveFilePicker = globalThis.genuineSavePicker; });
});
await step('14-open-a-page-and-come-back', async () => {
  await session.tap(/^齿轮/);
  await shows('转一下');
  await sleep(800);
  await picture('14-page');
  await session.tap('转一下');
  await sleep(800);
  await session.tap('返回');
  await isGone('转一下');
});
await step('15-pick-a-color', async () => {
  await session.tap('标记颜色', { index: 1 }).catch(() => session.tap('标记颜色'));
  await shows('色相');
  await sleep(1200);
  await picture('15-colors');
  const track = await session.find('色相');
  await session.press(track.x + track.w * 0.6, track.y + track.h / 2);
  await session.release();
  await sleep(600);
  await session.tap('完成');
  await isGone('色相');
});
await step('16-search', async () => {
  await session.tap('搜索文件');
  await sleep(600);
  await session.page.keyboard.type('外壳');
  await isGone('齿轮');
  await shows('外壳');
});

// The scene is all one element, so where a model stands is known from how the demo sets it up.
await step('17-choose-a-model', async () => {
  await session.tap('模型');
  await shows('点一下模型来选中');
  await sleep(1500);
  await session.tapAt(PHONE.width / 2, PHONE.height / 2);
  await shows('选中：方块');
});
await step('18-turn-the-camera', async () => {
  const { width, height } = PHONE;
  // Half a turn around: the cylinder, on the left before, is on the right.
  await session.drag(20, height * 0.3, 20 + Math.PI / 0.0075 * 0.8, height * 0.3, { steps: 12 });
  await sleep(1500);
  await session.tapAt(width / 2, height * 0.14);
  await shows('点一下模型来选中');
});
await step('19-two-fingers-come-nearer', async () => {
  const before = await session.page.screenshot();
  const y = PHONE.height * 0.4, x = PHONE.width / 2;
  const touches = (type, touchPoints) => session.cdp.send('Input.dispatchTouchEvent', { type, touchPoints });
  const fingers = (apart) => [{ x: x - apart, y, id: 1 }, { x: x + apart, y, id: 2 }];
  await touches('touchStart', fingers(40));
  for (const apart of [50, 65, 80, 95, 110]) {
    await touches('touchMove', fingers(apart));
    await sleep(200);
  }
  await touches('touchEnd', []);
  await sleep(1500);
  if (before.equals(await session.page.screenshot())) throw new Error('the picture is the same');
});
await step('20-cut', async () => {
  const slider = (await session.tree()).find(node => node.role === 'slider');
  await session.drag(slider.x + slider.w * 0.98, slider.y + slider.h / 2, slider.x + slider.w * 0.5, slider.y + slider.h / 2);
  await session.waitFor(async () => (await session.all(/^切到 (1\d|2\d) 毫米/)).length > 0, 8000, 200, 'the cut to be in the middle');
});
await step('21-zoom-with-the-wheel', async () => {
  const before = await session.page.screenshot();
  await session.page.keyboard.down('Control');
  for (let i = 0; i < 4; i++) await session.wheel(PHONE.width / 2, PHONE.height * 0.4, 100);
  await session.page.keyboard.up('Control');
  await sleep(1500);
  if (before.equals(await session.page.screenshot())) throw new Error('the picture is the same');
});
await step('22-the-time-is-the-readers', async () => {
  const timeZone = 'America/New_York';
  const theirs = await Session.open(browser, args[0], { ...PHONE, locale: 'en-US', timeZone }, { outDir, settleName: '22-start', frameMs: 50, appLaunch: { options: ['--gallery', 'controls'] } });
  try {
    await theirs.tap('Dates');
    const time = (at) => new Intl.DateTimeFormat('en-US', { timeZone, hour: 'numeric', minute: '2-digit' }).format(at).replace(/\s/g, ' ');
    const start = Date.now();
    await theirs.waitFor(async () => {
      const said = (await theirs.tree()).map(node => node.givenValue.replace(/\s/g, ' '));
      return [0, 1, 2].some(minutes => said.some(text => text.includes(time(start - minutes * 60000))));
    }, 8000, 200, `the time in ${timeZone} to show`);
  } finally { await theirs.page.context().close(); }
});
await step('23-each-mark-of-a-chart-is-read', async () => {
  const charts = await Session.open(browser, args[0], PHONE, { outDir, settleName: '23-start', frameMs: 50, appLaunch: { options: ['--gallery', 'charts'] } });
  try {
    await charts.waitFor(async () => (await charts.tree()).filter(node => node.name.startsWith('Day, ') && node.givenValue.startsWith('Sales, ') && node.w > 0 && node.h > 0).length >= 21, 15000, 300, 'three bars for each of seven days');
  } finally { await charts.page.context().close(); }
});

await session.close();
await browser.close();
console.log(failed === 0 ? 'every step passed' : `${failed} step(s) failed`);
process.exit(failed === 0 ? 0 : 1);
