/**
 * The effect packages in the gallery's exhibit, in the wide layout, with WebGPU and with WebGL 2:
 * the exhibit asks for no frames until it is played, moves while it is, and asks for none once it
 * is paused or scrolled out of sight; and the two draw the same picture.
 *
 *   node tools/visual/effect_smoke.mjs [baseUrl] [outDir]
 */
import { boundsOf, changedShare, DESKTOP, launchBrowser, Session, sleep } from './smoke_lib.mjs';

const [baseUrl = 'http://localhost:8792', outDir = '/tmp/effect_smoke'] = process.argv.slice(2);
const TITLE = 'Effect · 流体渐变';
const PANE = { x: 700, y: 400 };

const framesDrawn = (s) => s.page.evaluate(() => document.querySelector('canvas').valdiGlassRhi.lastPlan.frame);
async function framesWithin(s, ms) {
  const before = await framesDrawn(s);
  await sleep(ms);
  return (await framesDrawn(s)) - before;
}
async function atRest(s, when) {
  await s.settle();
  const frames = await framesWithin(s, 1500);
  if (frames !== 0) throw new Error(`${frames} frames in 1.5 s ${when}`);
}

// The page has only what is in sight or near it.
async function bringIntoSight(s) {
  await s.waitFor(async () => {
    await s.wheel(PANE.x, PANE.y, 500);
    return (await s.tree()).some((node) => node.name === TITLE);
  }, 30000, 1000, 'the exhibit to be there');
  await s.reveal(TITLE, { at: PANE, top: 100, bottom: 500 });
}

const failures = [];
const pictures = {};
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
    if (await framesWithin(s, 1500) === 0) throw new Error('no frames while it plays');
    const moved = changedShare(still, playing, area);
    if (moved < 0.2) throw new Error(`only ${(moved * 100).toFixed(1)}% of it changed while it played`);

    // Out of sight it stops by itself, and goes on when it is back.
    await s.wheel(PANE.x, PANE.y, -3000);
    await sleep(1500);
    await atRest(s, 'while it plays out of sight');
    await bringIntoSight(s);
    if (await framesWithin(s, 1500) === 0) throw new Error('no frames once it is back in sight');

    await s.tap('暂停');
    await atRest(s, 'after it was paused');
    console.log('ok  ', gpu);
  } catch (error) {
    failures.push(`${gpu}: ${error.message}`);
    await s.shot(`${gpu}-FAILED`);
  }
  failures.push(...s.badLogs().map((line) => `${gpu}: ${line}`));
  await s.close();
}
await browser.close();

if (pictures.webgpu && pictures.webgl2) {
  const differs = changedShare(pictures.webgpu, pictures.webgl2);
  console.log(`WebGPU and WebGL 2 differ in ${(differs * 100).toFixed(3)}% of the page`);
  if (differs > 0.001) failures.push('WebGPU and WebGL 2 draw different pictures');
}
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('effect_smoke: OK');
