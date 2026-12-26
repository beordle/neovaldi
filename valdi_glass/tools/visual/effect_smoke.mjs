/**
 * The effect packages in the gallery's exhibit, in the wide layout, with WebGPU and with WebGL 2:
 * the exhibit asks for no frames until it is played, moves while it is, and asks for none once it
 * is paused or scrolled out of sight; the one that reads two pictures shows the first, a mixture
 * and the second, and rests at each; the card shines where the pointer is, and rests with it there;
 * and the two draw the same picture.
 *
 *   node tools/visual/effect_smoke.mjs [baseUrl] [outDir]
 */
import { boundsOf, changedShare, DESKTOP, launchBrowser, Session, sleep } from './smoke_lib.mjs';

const [baseUrl = 'http://localhost:8792', outDir = '/tmp/effect_smoke'] = process.argv.slice(2);
const TITLE = 'Effect · 流体渐变';
const DISSOLVE = 'Effect · 溶解转场';
const HOLO = 'Effect · 全息卡片';
const PANE = { x: 700, y: 400 };

const framesDrawn = (s) => s.page.evaluate(() => document.querySelector('canvas').valdiGlassRhi.lastPlan.frame);
async function framesWithin(s, ms) {
  const before = await framesDrawn(s);
  await sleep(ms);
  return (await framesDrawn(s)) - before;
}
// A software renderer can take seconds over one.
async function moves(s, when) {
  const before = await framesDrawn(s);
  await s.waitFor(async () => (await framesDrawn(s)) > before + 1, 20000, 250, `a new frame ${when}`);
}
async function atRest(s, when) {
  await s.settle();
  const frames = await framesWithin(s, 1500);
  if (frames !== 0) throw new Error(`${frames} frames in 1.5 s ${when}`);
}

// The page has only what is in sight or near it.
async function bringIntoSight(s, name = TITLE) {
  await s.waitFor(async () => {
    await s.wheel(PANE.x, PANE.y, 500);
    return (await s.tree()).some((node) => node.name === name);
  }, 30000, 1000, 'the exhibit to be there');
  await s.reveal(name, { at: PANE, top: 100, bottom: 500 });
}

const failures = [];
const pictures = {};
const halves = {};
const cards = {};
const browser = await launchBrowser();
for (const gpu of ['webgpu', 'webgl2']) {
  const s = await Session.open(browser, baseUrl, DESKTOP, { outDir, query: gpu === 'webgl2' ? 'gpu=webgl2' : '' });
  try {
    await bringIntoSight(s);
    await atRest(s, 'before it is played');
    const title = await s.find(TITLE);
    const area = boundsOf([{ x: title.x, y: title.y + 40, w: 400, h: 150 }]);
    const still = await s.shot(`${gpu}-1-still`);
    pictures[gpu] = still;

    await s.tap('播放');
    await sleep(3000);
    const playing = await s.shot(`${gpu}-2-playing`);
    await moves(s, 'while it plays');
    const moved = changedShare(still, playing, area);
    if (moved < 0.2) throw new Error(`only ${(moved * 100).toFixed(1)}% of it changed while it played`);

    // Out of sight it stops by itself, and goes on when it is back.
    await s.wheel(PANE.x, PANE.y, -3000);
    await sleep(1500);
    await atRest(s, 'while it plays out of sight');
    await bringIntoSight(s);
    await moves(s, 'once it is back in sight');

    await s.tap('暂停');
    await atRest(s, 'after it was paused');

    await bringIntoSight(s, DISSOLVE);
    await atRest(s, 'before it dissolves');
    const from = await s.shot(`${gpu}-3-first`);
    const label = await s.find(DISSOLVE);
    const picture = boundsOf([{ x: label.x, y: label.y + 40, w: 400, h: 150 }]);
    const slider = await s.find('溶解进度');
    await s.page.mouse.click(slider.x + slider.w / 2, slider.y + slider.h / 2);
    await atRest(s, 'with the slider in the middle');
    const half = await s.shot(`${gpu}-4-half`);
    await s.tap('溶解');
    await sleep(2500);
    await atRest(s, 'after it dissolved');
    const to = await s.shot(`${gpu}-5-after`);
    for (const [what, a, b] of [['first and mixture', from, half], ['mixture and after', half, to]]) {
      const changed = changedShare(a, b, picture);
      if (changed < 0.1) throw new Error(`${what} differ in only ${(changed * 100).toFixed(1)}%`);
    }
    halves.area = picture; // The other effect was paused at a moment of its own.
    halves[gpu] = half;

    await bringIntoSight(s, HOLO);
    await s.tap('星河');
    await atRest(s, 'before the card is touched');
    const alone = await s.shot(`${gpu}-6-card`);
    const above = await s.find('星河');
    const card = boundsOf([{ x: PANE.x - 60, y: above.y + 60, w: 120, h: 180 }]);
    await s.page.mouse.move(PANE.x + 40, above.y + 130);
    await sleep(1500);
    await atRest(s, 'with the pointer still on the card');
    const lit = await s.shot(`${gpu}-7-card-lit`);
    const shone = changedShare(alone, lit, card);
    if (shone < 0.2) throw new Error(`only ${(shone * 100).toFixed(1)}% of the card changed under the pointer`);
    cards.area = card;
    cards[gpu] = lit;
    console.log('ok  ', gpu);
  } catch (error) {
    failures.push(`${gpu}: ${error.message}`);
    await s.shot(`${gpu}-FAILED`);
  }
  failures.push(...s.badLogs().map((line) => `${gpu}: ${line}`));
  await s.close();
}
await browser.close();

for (const { webgpu, webgl2, area } of [pictures, halves, cards]) {
  if (!webgpu || !webgl2) continue;
  const differs = changedShare(webgpu, webgl2, area);
  console.log(`WebGPU and WebGL 2 differ in ${(differs * 100).toFixed(3)}% of ${area ? 'the effect' : 'the page'}`);
  if (differs > 0.001) failures.push('WebGPU and WebGL 2 draw different pictures');
}
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('effect_smoke: OK');
