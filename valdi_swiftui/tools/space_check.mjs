// Turns the charts in space with a finger and with buttons, and selects in them, in a browser. The page is the demo's `--gallery space`.
//
//   node valdi_swiftui/tools/space_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
import { Checks } from './gallery_checks.mjs';

const checks = new Checks('space_check.mjs', 'space', 2);
const { open, step, shot, shows, names } = checks;
const angle = async () => (await checks.session.tree()).find((node) => node.name.startsWith('Viewing angle'));
const said = async () => JSON.stringify(await angle());

await open();
await step('the marks of a chart in space are read', async () => {
  await shows(/^Wing, \d+/);
  await shot('space 1');
});
const mark = async () => (await checks.session.tree()).find((node) => /^Wing, \d+/.test(node.name));
await step('a button turns the chart on a way', async () => {
  const before = await said();
  await checks.session.tap('Front');
  await checks.session.waitFor(async () => (await said()) !== before, 15000, 100, 'another angle');
  await checks.session.settle('front');
  await shot('space 2 front');
});
await step('a finger turns it', async () => {
  const before = await mark();
  const chart = await angle();
  const [x, y] = [chart.x + chart.w / 2, chart.y + chart.h / 2];
  await checks.session.drag(x, y, x + 80, y + 40);
  await checks.session.waitFor(async () => { const now = await mark(); return Math.hypot(now.x - before.x, now.y - before.y) > 3; }, 15000, 100, 'the marks to move');
  await checks.session.settle('turned');
  await shot('space 3 turned');
});
await step('a tap selects the nearest mark, and one beside them nothing', async () => {
  const one = await mark();
  await checks.session.tapAt(one.x + one.w / 2, one.y + one.h / 2);
  await shows(/^Wing \d+ mm/);
  const chart = await angle();
  await checks.session.tapAt(chart.x + 3, chart.y + 3);
  await shows('Nothing selected');
});
await step('it is seen with perspective', async () => {
  await checks.session.tap('Perspective');
  await checks.session.settle('perspective');
  await shot('space 4 perspective');
});
await step('all kinds of surfaces and symbols', async () => {
  for (const [name, title] of [['height', 'By height'], ['direction', 'By direction'], ['symbols', 'Symbols, a rule and a plane'], ['two', 'Two surfaces']]) {
    await checks.session.reveal(title, { top: 90, bottom: name === 'two' ? 700 : 260 });
    await checks.session.settle(name);
    await shot(`space 5 ${name}`);
  }
  if ((await names()).length === 0) throw new Error('nothing is read');
});
await checks.end();
