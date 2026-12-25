// Whether the console's composer moves smoothly between one row and two, as a finger scrolls.
//
//   node tools/visual/passage_smoke.mjs <url>
//
// The page's clock is moved by hand, a 60th of a second at a time, and the glass is read out of the
// engine's scene; nothing is drawn, so this takes seconds and does not depend on the machine.
import { launchBrowser, Session } from './smoke_lib.mjs';

const [baseUrl = 'http://localhost:8792'] = process.argv.slice(2);
const STYLES = ['吸入', '垂滴', '合流', '珠串'];
/** The rows are this far apart. The composer goes there in no fewer frames than this distance over MOST_PER_FRAME. */
const ROWS_APART = 70;
const MOST_PER_FRAME = 16;
/** A way that is chosen is shown once, and the scroll comes after that: 5 seconds, of the page's own time. */
const SHOWN_FRAMES = 300;

/** Runs in the page. Returns the composer's top in each frame of a scroll back and one onward. */
async function scrollAndWatch(framesFirst) {
  const engine = window.__smokeEngine;
  const wait = window.setTimeout.bind(window);
  window.requestAnimationFrame = () => 0;
  await new Promise(done => wait(done, 300));
  const FRAME_MS = 1000 / 60;
  const epoch = Date.now() - performance.now();
  let now = performance.now();
  let timers = [];
  let nextId = 1e6;
  performance.now = () => now;
  Date.now = () => epoch + now;
  window.setTimeout = (work, delay = 0, ...args) => {
    timers.push({ id: ++nextId, at: now + delay, run: () => work(...args) });
    return nextId;
  };
  window.clearTimeout = id => (timers = timers.filter(timer => timer.id !== id));

  const tops = [];
  const frame = async () => {
    now += FRAME_MS;
    const due = timers.filter(timer => timer.at <= now).sort((a, b) => a.at - b.at);
    timers = timers.filter(timer => !due.includes(timer));
    due.forEach(timer => timer.run());
    engine._neovaldi_step_frame(FRAME_MS / 1000);
    await new Promise(done => wait(done, 0));
    const { SceneHeader, GlassInstance } = await import('/scene_abi.mjs');
    const header = engine._neovaldi_get_header_ptr() >>> 2;
    const first = engine.HEAPU32[header + SceneHeader.GLASSES_PTR] >>> 2;
    const glasses = Array.from({ length: engine.HEAPU32[header + SceneHeader.GLASSES_COUNT] }, (_, i) => {
      const at = first + i * GlassInstance.WORDS;
      return { y: engine.HEAPF32[at + GlassInstance.Y], h: engine.HEAPF32[at + GlassInstance.H], w: engine.HEAPF32[at + GlassInstance.W] };
    });
    // The bar is under the composer, so of the wide glass at the bottom the composer comes last.
    tops.push(glasses.filter(({ y, w, h }) => y > 600 && w > 300 && h < 70).pop()?.y);
  };
  const scroll = async (from, by) => {
    let y = from;
    engine._neovaldi_pointer_event(0, 196, y, now);
    for (let i = 0; i < 18; i++) {
      await frame();
      y += by;
      engine._neovaldi_pointer_event(2, 196, y, now);
    }
    engine._neovaldi_pointer_event(1, 196, y, now);
    for (let i = 0; i < 60; i++) {
      await frame();
    }
    return tops.splice(0);
  };
  for (let i = 0; i < framesFirst; i++) {
    await frame();
  }
  tops.splice(0);
  return [await scroll(300, 5), await scroll(500, -5)];
}

const failures = [];
const browser = await launchBrowser();
for (const style of STYLES) {
  const session = await Session.open(browser, baseUrl, { width: 393, height: 852, touch: true }, { query: 'screen=console' });
  if (style !== STYLES[0]) {
    await session.tap(style);
  }
  const ways = await session.page.evaluate(scrollAndWatch, SHOWN_FRAMES);
  ways.forEach((tops, index) => {
    const steps = tops.slice(1).map((top, i) => top - tops[i]);
    const most = Math.max(...steps.map(Math.abs));
    const travelled = Math.abs(tops[tops.length - 1] - tops[0]);
    const name = `${style} ${index === 0 ? 'to one row' : 'to two rows'}`;
    const ok = most <= MOST_PER_FRAME && Math.abs(travelled - ROWS_APART) < 2;
    console.log(ok ? 'ok  ' : 'FAIL', name, `${travelled.toFixed(0)} points, at most ${most.toFixed(1)} in a frame:`, steps.filter(step => Math.abs(step) > 0.05).map(step => step.toFixed(1)).join(' '));
    if (!ok) failures.push(name);
  });
  await session.close();
}
await browser.close();
if (failures.length > 0) process.exit(1);
console.log('passage_smoke: OK');
