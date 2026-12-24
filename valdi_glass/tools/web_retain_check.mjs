#!/usr/bin/env node
// Checks that the Web compositor shows the same pixels with kept layers as without.
//
//   node tools/web_retain_check.mjs <url of index.html> [--out <dir>] [--steps <file.json>]
//                                   [--viewport 393x852] [--chrome <path>] [--allow-unretained]
//                                   [--save-all] [--verbose] [--settle-ms 90000]
//
// It drives the page through one fixed script of interactions three times, each in a fresh
// page: twice with every frame planned in full (`?retain=0`) and once as the page comes (kept
// layers, FramePlanInputs::retained_layers). After each step it waits for the page to stop
// rendering (30 animation frames in a row without a new picture) and reads the canvas back.
// It fails (exit 1) when
//   - a step's canvas with kept layers differs in any pixel from the canvas in full;
//   - any run logged a console error or threw;
//   - the third run did not in fact keep layers (an engine built before the switch existed),
//     unless --allow-unretained is given;
//   - there is no step to compare (an empty --steps file), or the three runs did not all
//     record the same steps;
//   - a step differs between the two runs in full. The page then does not show the same
//     thing twice for the same input (an animation that never ends, a step that depends on
//     the clock), and that step proves nothing either way: it is reported as such, and the
//     steps after it are compared all the same.
// --out is where the pictures of a step that differs are written (with --save-all, of every
// step). It prints, for each step, what the frames of that step asked of the GPU in each run (frames
// rendered, plan steps, draws, backdrop captures, blur passes, target copies), from
// SceneCompositor.lastPlan.
//
// The two switches it uses are web/scene_compositor.mjs's: `canvas.valdiGlassRhi` (the compositor of
// a canvas) and its `retainedLayers`. The script sets `retainedLayers` itself, so it does not
// depend on the page reading `?retain=0`; it passes the flag in the URL all the same.
//
// The steps and their coordinates are for the demo app at 393 x 852 (STEPS below). Another app
// or layout: pass --steps with a JSON array of the same shape.
//
// Needs Playwright (`npm i playwright`, or NODE_PATH pointing at an installation) and a
// Chrome/Chromium with WebGPU; without a GPU it runs on SwiftShader.

import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

const require = createRequire(import.meta.url);
function loadPlaywright() {
  const roots = [undefined, ...(process.env.NODE_PATH || '').split(path.delimiter).filter(Boolean)];
  for (const root of roots) {
    try {
      return require(root ? path.join(root, 'playwright') : 'playwright');
    } catch (err) {
      if (err.code !== 'MODULE_NOT_FOUND') throw err;
    }
  }
  console.error('web_retain_check: Playwright is not installed (npm i playwright, or set NODE_PATH).');
  process.exit(2);
}

// What a step can be:
//   { name, click: [x, y] }                       a tap
//   { name, drag: [x0, y0, x1, y1], moves: n }    press, n moves, release; captured after each move too
//   { name, wheel: [x, y, dy], times: n }         n wheel events at (x, y); captured after each
//   { name, key: 'Escape' }                       a key press
//   { name, type: 'text' }                        typed into whatever has the focus
//   { name, ..., blink: ms }                      after the input, if any: every picture the canvas
//                                                 shows over `ms` (a caret that blinks shows two)
//   { name, resize: [w, h] }                      the window
//   { name, wait: ms }                            nothing, for `ms`
const DOCK_Y = 805;
const TAB_X = [47, 97, 147, 197, 247];
const STEPS = [
  { name: 'start', wait: 0 },
  { name: 'tab1', click: [TAB_X[1], DOCK_Y] },
  { name: 'tab1_popover', click: [290, 515] },
  { name: 'tab1_popover_closed', click: [196, 120] },
  { name: 'tab2', click: [TAB_X[2], DOCK_Y] },
  { name: 'tab2_alert', click: [100, 565] },
  { name: 'tab2_alert_closed', key: 'Escape' },
  { name: 'tab3', click: [TAB_X[3], DOCK_Y] },
  { name: 'tab4', click: [TAB_X[4], DOCK_Y] },
  // The text field of that page. While it has the focus its caret blinks, so what is compared
  // is every picture shown over a while, not one.
  { name: 'field_focus', click: [150, 627], blink: 2000 },
  { name: 'field_typed', type: 'ab', blink: 1500 },
  { name: 'field_blurred', click: [196, 30] },
  { name: 'tab0', click: [TAB_X[0], DOCK_Y] },
  { name: 'theme_dark', click: [87, 84] },
  { name: 'theme_back', click: [40, 84] },
  { name: 'sheet_open', click: [350, DOCK_Y] },
  { name: 'sheet_closed', click: [196, 80] },
  { name: 'slider', drag: [150, 546, 290, 546], moves: 8 },
  { name: 'slider_back', drag: [290, 546, 150, 546], moves: 4 },
  { name: 'scroll', wheel: [196, 400, 40], times: 6 },
  { name: 'scroll_back', wheel: [196, 400, -40], times: 6 },
  { name: 'resize_wide', resize: [1100, 720] },
  { name: 'resize_back', resize: [393, 852] },
];

function parseArgs(argv) {
  const opt = { url: null, out: null, steps: null, viewport: [393, 852], chrome: null, allowUnretained: false, saveAll: false, verbose: false, settleMs: SETTLE_MAX_MS };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--out') opt.out = argv[++i];
    else if (a === '--steps') opt.steps = argv[++i];
    else if (a === '--viewport') opt.viewport = argv[++i].split('x').map(Number);
    else if (a === '--chrome') opt.chrome = argv[++i];
    else if (a === '--allow-unretained') opt.allowUnretained = true;
    else if (a === '--save-all') opt.saveAll = true;
    else if (a === '--verbose') opt.verbose = true;
    else if (a === '--settle-ms') opt.settleMs = Number(argv[++i]);
    else if (!a.startsWith('--') && !opt.url) opt.url = a;
    else usage();
  }
  if (!opt.url || opt.viewport.length !== 2 || !opt.viewport.every((n) => n > 0)) usage();
  return opt;
}

function usage() {
  console.error('usage: node tools/web_retain_check.mjs <url of index.html> [--out <dir>] [--steps <file.json>]\n' +
                '                                         [--viewport WxH] [--chrome <path>] [--allow-unretained] [--save-all] [--verbose] [--settle-ms N]');
  process.exit(2);
}

// Runs in the page: counts what every rendered frame asked of the GPU, and reads the canvas.
function installProbe() {
  const canvas = document.querySelector('canvas');
  const rhi = canvas && canvas.valdiGlassRhi;
  if (!rhi) return false;
  if (globalThis.__retainProbe) return true;
  const zero = () => ({ frames: 0, steps: 0, draws: 0, captures: 0, blurPasses: 0, copies: 0, damagePx: 0 });
  const probe = { work: zero(), rendered: 0, idleFrames: 0, keptFrames: 0 };
  // Animation frames since the page last rendered: the page steps its engine once in each.
  const tick = () => { probe.idleFrames++; requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
  const render = rhi.renderWasmScene.bind(rhi);
  rhi.renderWasmScene = (...args) => {
    const drawn = render(...args);
    if (drawn) {
      const p = rhi.lastPlan;
      probe.rendered++;
      probe.idleFrames = 0;
      if (p.retained) probe.keptFrames++;
      const w = probe.work;
      w.frames++;
      w.steps += p.steps; w.draws += p.draws; w.captures += p.captures; w.blurPasses += p.blurPasses;
      w.copies += p.copies; w.damagePx += p.damagePx;
    }
    return drawn;
  };
  probe.takeWork = () => { const w = probe.work; probe.work = zero(); return w; };
  // The canvas as it is shown: a WebGPU canvas holds its picture only within the task that
  // drew it, so the last frame is shown again first.
  const copy = document.createElement('canvas');
  probe.read = (withPng) => {
    rhi.presentLastFrame();
    copy.width = canvas.width;
    copy.height = canvas.height;
    const ctx = copy.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(canvas, 0, 0);
    const px = ctx.getImageData(0, 0, copy.width, copy.height).data;
    let h1 = 0x811c9dc5, h2 = 0x01000193;
    for (let i = 0; i < px.length; i++) {
      h1 = Math.imul(h1 ^ px[i], 0x01000193);
      h2 = Math.imul(h2 + px[i], 0x85ebca6b) ^ (h2 >>> 13);
    }
    const hash = (h1 >>> 0).toString(16).padStart(8, '0') + (h2 >>> 0).toString(16).padStart(8, '0');
    return { hash, w: copy.width, h: copy.height, png: withPng ? copy.toDataURL('image/png') : null };
  };
  // How many pixels of two pictures differ, and the box they lie in.
  probe.diff = async (a, b) => {
    const load = (url) => new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = reject;
      img.src = url;
    });
    const [ia, ib] = await Promise.all([load(a), load(b)]);
    if (ia.width !== ib.width || ia.height !== ib.height) return { sizes: [ia.width, ia.height, ib.width, ib.height] };
    const data = (img) => {
      const c = document.createElement('canvas');
      c.width = img.width; c.height = img.height;
      const ctx = c.getContext('2d');
      ctx.drawImage(img, 0, 0);
      return ctx.getImageData(0, 0, c.width, c.height).data;
    };
    const da = data(ia), db = data(ib);
    let count = 0, x0 = ia.width, y0 = ia.height, x1 = -1, y1 = -1, most = 0;
    for (let i = 0; i < da.length; i += 4) {
      const d = Math.max(Math.abs(da[i] - db[i]), Math.abs(da[i + 1] - db[i + 1]), Math.abs(da[i + 2] - db[i + 2]), Math.abs(da[i + 3] - db[i + 3]));
      if (d === 0) continue;
      count++;
      most = Math.max(most, d);
      const x = (i / 4) % ia.width, y = Math.floor(i / 4 / ia.width);
      x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y);
    }
    return { count, most, box: count ? [x0, y0, x1 + 1, y1 + 1] : null };
  };
  globalThis.__retainProbe = probe;
  return true;
}

const CARET_QUIET_FRAMES = 12; // Less than half a blink of a caret at 60 frames a second.
const BLINKS_TO_SEE = 4;        // Frames a blinking caret must have caused before its pictures are counted.
const QUIET_FRAMES = 30;   // Animation frames in a row without a new picture: the page has stopped.
const SETTLE_MAX_MS = 90000; // --settle-ms: a software GPU renders a frame of the demo in a second or two.

async function runOnce(browser, opt, steps, retained) {
  const errors = [];
  const page = await browser.newPage({ viewport: { width: opt.viewport[0], height: opt.viewport[1] }, deviceScaleFactor: 1 });
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text().slice(0, 300)); });
  page.on('pageerror', (e) => errors.push('page error: ' + String(e).slice(0, 300)));
  const url = new URL(opt.url);
  url.searchParams.set('debug', '');
  if (!retained) url.searchParams.set('retain', '0');
  await page.goto(url.href);
  await page.waitForFunction(installProbe, null, { timeout: 60000 });
  await page.evaluate((on) => { document.querySelector('canvas').valdiGlassRhi.retainedLayers = on; }, retained);
  // The first frame may have been rendered before the probe was there.
  await page.waitForFunction(() => document.querySelector('canvas').valdiGlassRhi.lastPlan.steps > 0, null, { timeout: 60000 });

  const settle = () => page.waitForFunction(
    (frames) => globalThis.__retainProbe.idleFrames >= frames, QUIET_FRAMES, { timeout: opt.settleMs, polling: 50 },
  ).then(() => true, () => false);
  // Before an input: the frames the page was idle until now say nothing about what follows.
  const act = async (input) => {
    await page.evaluate(() => { globalThis.__retainProbe.idleFrames = 0; });
    await input();
  };
  const read = (withPng = true) => page.evaluate((png) => globalThis.__retainProbe.read(png), withPng);

  const results = [];
  const record = async (name, extra = {}) => {
    const quiet = extra.pictures ? true : await settle();
    const shot = await read();
    const work = await page.evaluate(() => globalThis.__retainProbe.takeWork());
    results.push({ name, quiet, hash: shot.hash, png: shot.png, size: [shot.w, shot.h], work, ...extra });
    if (opt.verbose) process.stderr.write(`  ${retained ? 'kept' : 'full'} ${name}${quiet ? '' : ' (still rendering)'}\n`);
  };
  await settle();
  await page.evaluate(() => globalThis.__retainProbe.takeWork());

  // Every distinct picture over a time: the set must be the same in every run, so a caret that
  // is never erased (one picture where there should be two) is a difference.
  const recordOver = async (name, ms) => {
    const seen = new Map();
    const rendered = () => page.evaluate(() => globalThis.__retainProbe.rendered);
    const first = await rendered();
    const start = Date.now();
    for (;;) {
      const shot = await read();
      if (!seen.has(shot.hash)) seen.set(shot.hash, shot.png);
      const frames = (await rendered()) - first;
      const waited = Date.now() - start;
      // Long enough: the time asked for, and either nothing is blinking or it has blinked a
      // few times (a slow GPU takes longer over each).
      if (waited >= ms && (frames === 0 || frames >= BLINKS_TO_SEE)) break;
      if (waited >= opt.settleMs) break;
      await page.waitForTimeout(40);
    }
    const hashes = [...seen.keys()].sort();
    await record(name, { pictures: hashes, pngs: hashes.map((h) => seen.get(h)) });
  };

  for (const step of steps) {
    if (step.blink) {
      if (step.click) await act(() => page.mouse.click(step.click[0], step.click[1]));
      if (step.key) await act(() => page.keyboard.press(step.key));
      if (step.type) await act(() => page.keyboard.type(step.type, { delay: 60 }));
      // Let what the input started finish first. A caret alone never lets the page go quiet
      // for long, but between two blinks it is quiet for a while, which an animation never is.
      await page.waitForFunction((frames) => globalThis.__retainProbe.idleFrames >= frames, CARET_QUIET_FRAMES,
        { timeout: opt.settleMs, polling: 20 }).catch(() => {});
      await recordOver(step.name, step.blink);
    } else if (step.click) {
      await act(() => page.mouse.click(step.click[0], step.click[1]));
      await record(step.name);
    } else if (step.drag) {
      const [x0, y0, x1, y1] = step.drag;
      const n = step.moves || 4;
      await page.mouse.move(x0, y0);
      await page.mouse.down();
      for (let i = 1; i <= n; i++) {
        await act(() => page.mouse.move(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n));
        await record(`${step.name}.${i}`);
      }
      await act(() => page.mouse.up());
      await record(`${step.name}.released`);
    } else if (step.wheel) {
      await page.mouse.move(step.wheel[0], step.wheel[1]);
      for (let i = 1; i <= (step.times || 1); i++) {
        await act(() => page.mouse.wheel(0, step.wheel[2]));
        await record(`${step.name}.${i}`);
      }
    } else if (step.key) {
      await act(() => page.keyboard.press(step.key));
      await record(step.name);
    } else if (step.type) {
      await act(() => page.keyboard.type(step.type, { delay: 60 }));
      await record(step.name);
    } else if (step.resize) {
      await act(() => page.setViewportSize({ width: step.resize[0], height: step.resize[1] }));
      await record(step.name);
    } else {
      await act(() => page.waitForTimeout(step.wait || 0));
      await record(step.name);
    }
  }
  const keptFrames = await page.evaluate(() => globalThis.__retainProbe.keptFrames);
  const rendered = await page.evaluate(() => globalThis.__retainProbe.rendered);
  return { page, results, errors, keptFrames, rendered };
}

function savePng(dir, name, dataUrl) {
  if (!dir || !dataUrl) return;
  fs.writeFileSync(path.join(dir, name + '.png'), Buffer.from(dataUrl.split(',')[1], 'base64'));
}

async function main() {
  const opt = parseArgs(process.argv.slice(2));
  const steps = opt.steps ? JSON.parse(fs.readFileSync(opt.steps, 'utf8')) : STEPS;
  if (!Array.isArray(steps) || steps.length === 0) {
    console.error(`web_retain_check: ${opt.steps} holds no steps (a JSON array of them is expected), so nothing would be compared`);
    process.exit(2);
  }
  if (opt.out) fs.mkdirSync(opt.out, { recursive: true });
  const { chromium } = loadPlaywright();
  const browser = await chromium.launch({
    executablePath: opt.chrome || undefined,
    args: ['--enable-unsafe-webgpu', '--enable-features=Vulkan,WebGPU', '--use-vulkan=swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'],
  });
  const failures = [];
  try {
    const full = await runOnce(browser, opt, steps, false);
    const again = await runOnce(browser, opt, steps, false);
    const kept = await runOnce(browser, opt, steps, true);

    const fmt = (w) => `${String(w.frames).padStart(3)} fr ${String(w.steps).padStart(5)} st ${String(w.draws).padStart(5)} dr ${String(w.captures).padStart(3)} cap ${String(w.blurPasses).padStart(4)} blur ${String(w.copies).padStart(3)} cp`;
    console.log(`${'step'.padEnd(24)} ${'in full'.padEnd(44)} | kept layers`);
    const keys = ['frames', 'steps', 'draws', 'captures', 'blurPasses', 'copies'];
    const sum = { full: Object.fromEntries(keys.map((k) => [k, 0])), kept: Object.fromEntries(keys.map((k) => [k, 0])) };
    const picture = (r) => (r.pictures ? r.pictures.join() : r.hash);
    // The comparison below walks the first run's records. None, or runs that recorded different
    // things, would leave steps uncompared and still end in "ok".
    const recorded = (run) => run.results.map((r) => r.name).join('\n');
    if (full.results.length === 0) failures.push('no step recorded a picture, so nothing was compared');
    if (recorded(again) !== recorded(full) || recorded(kept) !== recorded(full)) {
      failures.push(`the three runs did not record the same steps (${full.results.length}, ${again.results.length} and ${kept.results.length} pictures)`);
    }
    const comparable = Math.min(full.results.length, again.results.length, kept.results.length);
    for (let i = 0; i < comparable; i++) {
      const a = full.results[i], a2 = again.results[i], b = kept.results[i];
      for (const k of keys) { sum.full[k] += a.work[k]; sum.kept[k] += b.work[k]; }
      const save = () => {
        if (a.pictures) {
          a.pngs.forEach((png, k) => savePng(opt.out, `${a.name}.full.${k}`, png));
          a2.pngs.forEach((png, k) => savePng(opt.out, `${a.name}.full_again.${k}`, png));
          b.pngs.forEach((png, k) => savePng(opt.out, `${a.name}.kept.${k}`, png));
        } else {
          savePng(opt.out, `${a.name}.full`, a.png);
          savePng(opt.out, `${a.name}.full_again`, a2.png);
          savePng(opt.out, `${a.name}.kept`, b.png);
        }
      };
      let verdict = a.pictures ? `same ${a.pictures.length} picture(s) over time` : 'same';
      if (picture(a) !== picture(a2)) {
        verdict = 'NOT REPRODUCIBLE: the two runs in full differ, so this step proves nothing';
      } else if (picture(a) !== picture(b)) {
        if (a.pictures) {
          verdict = `DIFFERENT pictures over time: ${a.pictures.length} in full, ${b.pictures.length} kept`;
        } else {
          const d = await kept.page.evaluate(([x, y]) => globalThis.__retainProbe.diff(x, y), [a.png, b.png]);
          verdict = d.sizes ? `DIFFERENT sizes ${d.sizes.join('x')}` : `DIFFERENT in ${d.count} pixels, by up to ${d.most}/255, within [${d.box}]`;
        }
      }
      if (!a.quiet || !a2.quiet || !b.quiet) verdict += ' (the page had not stopped rendering)';
      if (opt.saveAll || !verdict.startsWith('same')) save();
      if (!verdict.startsWith('same')) failures.push(`${a.name}: ${verdict}`);
      console.log(`${a.name.padEnd(24)} ${fmt(a.work)} | ${fmt(b.work)}  ${verdict}`);
    }
    console.log(`${'total'.padEnd(24)} ${fmt(sum.full)} | ${fmt(sum.kept)}`);
    console.log(`frames with kept layers: ${full.keptFrames}/${full.rendered} and ${again.keptFrames}/${again.rendered} in the runs in full, ${kept.keptFrames}/${kept.rendered} in the third`);

    for (const [name, run] of [['in full', full], ['in full again', again], ['kept layers', kept]]) {
      for (const e of run.errors) failures.push(`console error (${name}): ${e}`);
    }
    if (full.keptFrames !== 0 || again.keptFrames !== 0) failures.push('a run in full kept layers: the switch did not turn them off');
    if (kept.keptFrames === 0 && !opt.allowUnretained) {
      failures.push('the third run kept no layers: this engine has no neovaldi_set_retained_layers (rebuild the Wasm), so nothing was compared');
    }
  } finally {
    await browser.close();
  }
  if (failures.length) {
    console.log(`\nFAILED (${failures.length}):`);
    for (const f of failures) console.log('  ' + f);
    process.exit(1);
  }
  console.log(`\nok (${steps.length} steps): every step shows the same pixels with kept layers as in full, and no console errors`);
}

main().catch((err) => {
  console.error(err);
  process.exit(2);
});
