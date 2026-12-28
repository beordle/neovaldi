// Uses the demo as a person would, in a browser: adds a job, ticks one off, opens the menu, the
// alert and the sheet, turns the toggle and drags the slider. What it checks is what a screen
// reader is told, which comes from the same elements as the picture.
//
//   node valdi_swiftui/tools/demo_journey.mjs <baseUrl> --out <dir>
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshots go
import fs from 'node:fs';
import { PHONE, Session, launchBrowser, sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const at = args.indexOf('--out');
const outDir = at >= 0 ? args.splice(at, 2)[1] : undefined;
if (!args[0] || !outDir) {
  console.error('usage: node demo_journey.mjs <baseUrl> --out <dir>');
  process.exit(2);
}
fs.mkdirSync(outDir, { recursive: true });

const browser = await launchBrowser();
const session = await Session.open(browser, args[0], PHONE, { outDir, settleName: '0-start' });
let failed = 0;

const names = async () => (await session.tree()).map(node => node.name || node.value);
const shows = (text, ms = 8000) =>
  session.waitFor(async () => (await names()).some(name => name.includes(text)), ms, 200, `"${text}" to show`);
const isGone = (text, ms = 8000) =>
  session.waitFor(async () => !(await names()).some(name => name.includes(text)), ms, 200, `"${text}" to go`);
const picture = name => session.page.screenshot({ path: `${outDir}/${name}.png` });

async function step(name, run) {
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
  await session.tap('trash', { index: 0 });
  await isGone('齿轮盒');
  await shows('共 2 个');
});
await step('3-count-copies', async () => {
  await session.tap('×1', { index: 0 });
  await shows('×2');
});
await step('4-pick-in-a-menu', async () => {
  await session.tap(/PLA/);
  await session.tap('PETG');
  await isGone('TPU');
  await shows('PETG');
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
  await session.tap('info circle');
  await shows('NeoValdi');
  await sleep(1200);
  await picture('8-sheet');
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

await session.close();
await browser.close();
console.log(failed === 0 ? 'every step passed' : `${failed} step(s) failed`);
process.exit(failed === 0 ? 0 : 1);
