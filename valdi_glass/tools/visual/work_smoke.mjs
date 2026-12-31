// How much work the page does for a frame, in what can be counted.
//
//   node tools/visual/work_smoke.mjs <url>
//
// Milliseconds on a machine without a GPU say nothing about a phone; how often the page draws, and
// what it asks of the GPU each time, are the same everywhere. The page's clock is moved by hand, a
// 60th of a second at a time, and in place of the GPU there is a device that counts and draws nothing.
// Nor is anything drawn before: without a GPU a picture of some pages takes longer than one waits for it.
//
// Fails if a page at rest draws, does not come to rest soon after a scroll, or asks for more in a
// frame of a scroll than BUDGET. A change that is worth more work raises the budget, and says why.
import { launchBrowser, Session } from './smoke_lib.mjs';

const [baseUrl = 'http://localhost:8792'] = process.argv.slice(2);
const PAGES = ['', 'screen=console', 'screen=liquid', 'screen=play', 'screen=ice', 'screen=light', 'screen=wall', 'screen=sites'];
/** The most in any one frame of a scroll, but for one that works out the shape of a glass. */
const BUDGET = {
  // One for the content, one for what floats over it, five of blur, one to the canvas. And one more
  // when only part of the page is drawn again: what is under its glass has to be there, and
  // captured, before the rest of that part. The frame draws less for it, not more.
  passes: 9,
  captures: 1,
  blurPasses: 5,
  // The rectangles, letters and glasses of a frame, sent anew for each.
  instanceKB: 30,
};
/** What a page may ask for beyond that. */
const BUDGET_OF = {
  // The site that comes to the middle rises over its neighbours: glass over glass, which has to see
  // them, so what is beneath it is captured and blurred once more.
  'screen=sites': { passes: 14, captures: 2, blurPasses: 10 },
};
/**
 * How often the shape of a glass that is no rounded box may be worked out in the two scrolls: nine
 * passes, once, when it first comes on screen. It is kept after that.
 */
const MOST_SHAPES = 2;
/** A fling and the springs it sets off are over by then. */
const FRAMES_TO_REST = 240;

/** A page that still draws after so many was never going to stop. */
const FRAMES_TO_OPEN = 1200;

/** Runs in the page. */
async function count({ framesToOpen, framesToRest }) {
  const engine = window.__smokeEngine;
  const compositor = document.getElementById('gpu-canvas').valdiGlassRhi;
  delete compositor.renderWasmScene; // The session's, which draws only when asked.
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

  let work;
  const texture = (w, h) => ({ w, h });
  compositor.device = {
    ready: true,
    createTarget: texture,
    createTexture: texture,
    destroyTexture() {},
    writeTexture() {},
    beginFrame() {},
    uniforms: words => words,
    instances(bytes) {
      work.instanceKB += bytes.byteLength / 1024;
      return bytes;
    },
    beginPass: () => void work.passes++,
    setScissor() {},
    draw() {},
    endPass() {},
    copy() {},
    present: () => void work.passes++,
    submit() {},
  };
  compositor._createResources();
  engine._neovaldi_invalidate_presentation();

  const frame = async () => {
    now += FRAME_MS;
    const due = timers.filter(timer => timer.at <= now).sort((a, b) => a.at - b.at);
    timers = timers.filter(timer => !due.includes(timer));
    due.forEach(timer => timer.run());
    work = { passes: 0, captures: 0, blurPasses: 0, instanceKB: 0 };
    const drawn = engine._neovaldi_step_frame(FRAME_MS / 1000) !== 0;
    if (drawn) {
      compositor.renderWasmScene(engine, engine._neovaldi_get_header_ptr());
      work.captures = compositor.lastPlan.captures;
      work.blurPasses = compositor.lastPlan.blurPasses;
    }
    await new Promise(done => wait(done, 0));
    return drawn ? work : undefined;
  };
  const drawnIn = async frames => {
    let drawn = 0;
    for (let i = 0; i < frames; i++) {
      if (await frame()) drawn++;
    }
    return drawn;
  };

  // What moves as the page opens is over when nothing was drawn for a second.
  for (let i = 0, still = 0; i < framesToOpen && still < 60; i++) still = (await frame()) ? 0 : still + 1;
  const result = { atRest: await drawnIn(120), scrolled: 0, shapes: 0, most: {}, afterwards: 0 };
  for (const by of [6, -6]) {
    let y = by > 0 ? 400 : 640;
    engine._neovaldi_pointer_event(0, 196, y, now);
    for (let i = 0; i < 40; i++) {
      const done = await frame();
      if (done) {
        result.scrolled++;
        const { jfaFields } = compositor.lastPlan;
        result.shapes += jfaFields;
        if (jfaFields > 0) done.passes = 0;
        for (const [name, amount] of Object.entries(done)) result.most[name] = Math.max(result.most[name] ?? 0, amount);
      }
      y += by;
      engine._neovaldi_pointer_event(2, 196, y, now);
    }
    engine._neovaldi_pointer_event(1, 196, y, now);
    await drawnIn(framesToRest);
    result.afterwards += await drawnIn(60);
  }
  return result;
}

const failures = [];
const browser = await launchBrowser();
for (const query of PAGES) {
  const name = query || 'gallery';
  const budget = { ...BUDGET, ...BUDGET_OF[query] };
  const session = await Session.open(browser, baseUrl, { width: 393, height: 852, touch: true }, { query, settles: false, drawsOnlyWhenAsked: true });
  await session.page.waitForLoadState('networkidle');
  const { atRest, scrolled, shapes, most, afterwards } = await session.page.evaluate(count, { framesToOpen: FRAMES_TO_OPEN, framesToRest: FRAMES_TO_REST });
  const wrong = [
    atRest > 0 && `${atRest} of 120 frames drawn at rest`,
    afterwards > 0 && `${afterwards} frames still drawn ${FRAMES_TO_REST} after a scroll`,
    shapes > MOST_SHAPES && `${shapes} shapes worked out, over ${MOST_SHAPES}`,
    ...Object.keys(budget).map(what => most[what] > budget[what] && `${most[what].toFixed(0)} ${what} in a frame, over ${budget[what]}`),
  ].filter(Boolean);
  const measured = Object.entries(most).map(([what, amount]) => `${amount.toFixed(0)} ${what}`).join(', ');
  console.log(wrong.length === 0 ? 'ok  ' : 'FAIL', name, `at rest ${atRest}, scroll drew ${scrolled} frames and ${shapes} shapes, at most: ${measured || 'nothing'}`, wrong.join('; '));
  failures.push(...wrong);
  await session.close();
}
await browser.close();
if (failures.length > 0) process.exit(1);
console.log('work_smoke: OK');
