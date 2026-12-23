// node tools/visual/emoji_input.js <baseUrl> <outDir> [fieldX,fieldY] [query]
//
// Types text with emoji into the gallery's text field (the dock's fifth tab) and shows that each
// emoji is one unit to the caret and to backspace. Screenshots go to <outDir>:
//   emoji_typed.png          哈哈😂👨‍👩‍👧‍👦🇨🇳ok in the field, every emoji drawn in colour, no gaps
//   emoji_caret_<n>.png      the caret after n presses of ArrowLeft: before k, o, the flag, the
//                            family, the face, then each 哈; never inside an emoji
//   emoji_backspace_<n>.png  from the end, n presses of Backspace: one removes one whole emoji
// It fails when the engine does not ask the browser for exactly the three emoji, when the caret or
// a backspace lands inside one, or when the page logs an error. What the pictures look like is for
// a person to check. Without the field's position it is looked for
// down the middle of the page.
const { chromium } = require('playwright');
const fs = require('fs');
const [url, out, fieldArg, query = 'debug'] = process.argv.slice(2);
if (!url || !out) {
  console.error('usage: node emoji_input.js <baseUrl> <outDir> [fieldX,fieldY] [query]');
  process.exit(2);
}
fs.mkdirSync(out, { recursive: true });
const DOCK_Y = 805, TEXT_TAB_X = 247;
const FACE = '\u{1F602}', FAMILY = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}', FLAG = '\u{1F1E8}\u{1F1F3}';
const TEXT = '\u54C8\u54C8' + FACE + FAMILY + FLAG + 'ok';
// The caret's offsets, in UTF-16 units, from the end leftwards.
const CLUSTERS = ['\u54C8', '\u54C8', FACE, FAMILY, FLAG, 'o', 'k'];

(async () => {
  const b = await chromium.launch({ args: ['--enable-unsafe-webgpu', '--enable-features=Vulkan,WebGPU', '--use-vulkan=swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const errs = [];
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1 });
  p.on('console', m => { if (m.type() === 'error') errs.push(m.text().slice(0, 300)); });
  p.on('pageerror', e => errs.push('PAGEERR ' + String(e).slice(0, 300)));
  // Which clusters the engine asks the page to draw: emoji_raster.mjs draws on a canvas of its
  // own, off screen, and nothing else in the page draws text.
  await p.addInitScript(() => {
    globalThis.__emojiAsked = [];
    const proto = globalThis.OffscreenCanvasRenderingContext2D && OffscreenCanvasRenderingContext2D.prototype;
    if (!proto) return;
    const fillText = proto.fillText;
    proto.fillText = function (text, ...rest) {
      const entry = text + ' @ ' + this.font.split(' ')[0];
      if (!globalThis.__emojiAsked.includes(entry)) globalThis.__emojiAsked.push(entry);
      return fillText.call(this, text, ...rest);
    };
  });
  await p.goto(url + '/index.html?' + query);
  await p.addStyleTag({ content: '#telemetry{opacity:0 !important}' });
  await p.waitForTimeout(9000);

  const settle = async (name) => {
    let prev = await p.screenshot();
    for (let i = 0; i < 8; i++) {
      await p.waitForTimeout(1000);
      const cur = await p.screenshot();
      if (cur.equals(prev)) break;
      prev = cur; // A blinking caret never settles: the last picture is kept.
    }
    fs.writeFileSync(`${out}/${name}.png`, prev);
  };
  const editing = () => p.evaluate(() => document.getElementById('text-input').classList.contains('active'));
  const field = () => p.evaluate(() => {
    const el = document.getElementById('text-input');
    return { value: el.value, start: el.selectionStart, end: el.selectionEnd };
  });

  await p.mouse.click(TEXT_TAB_X, DOCK_Y);
  await p.waitForTimeout(5000);
  await settle('emoji_tab');

  // The field: where it was said to be, or the first place down the page that starts editing.
  let found = null;
  const candidates = fieldArg ? [fieldArg.split(',').map(Number)] : [];
  for (let y = 140; y <= 720 && !fieldArg; y += 20) candidates.push([196, y]);
  for (const [x, y] of candidates) {
    await p.mouse.click(x, y);
    await p.waitForTimeout(700);
    if (await editing()) { found = [x, y]; break; }
  }
  if (!found) {
    console.error('FAIL no text field started editing; pass its position as fieldX,fieldY (see emoji_tab.png)');
    await b.close();
    process.exit(1);
  }
  console.log('field at', found.join(','));

  // Clear what the field holds, then type as an input method would: whole clusters at a time.
  await p.keyboard.press('Control+A');
  await p.keyboard.press('Backspace');
  for (const cluster of CLUSTERS) {
    await p.keyboard.insertText(cluster);
    await p.waitForTimeout(250);
  }
  await p.waitForTimeout(1500);
  await settle('emoji_typed');
  const typed = await field();
  if (typed.value !== TEXT) errs.push('FIELD holds ' + JSON.stringify(typed.value));

  // Did the engine ask for each emoji, and for nothing that is not one?
  const asked = await p.evaluate(() => globalThis.__emojiAsked);
  console.log('engine asked the browser to draw:', JSON.stringify(asked));
  for (const cluster of [FACE, FAMILY, FLAG]) {
    if (!asked.some((entry) => entry.startsWith(cluster + ' @ '))) errs.push('NOT ASKED ' + JSON.stringify(cluster));
  }
  for (const entry of asked) {
    if (![FACE, FAMILY, FLAG].some((cluster) => entry.startsWith(cluster + ' @ '))) errs.push('ASKED for what is no emoji: ' + JSON.stringify(entry));
  }
  const drawn = await p.evaluate(async (clusters) => {
    const { createEmojiRasterizer } = await import('./emoji_raster.mjs');
    const rasterize = createEmojiRasterizer();
    return clusters.map((cluster) => !!rasterize(cluster, 34));
  }, [FACE, FAMILY, FLAG]);
  console.log('this browser draws face/family/flag in colour:', JSON.stringify(drawn));
  if (drawn.includes(false)) console.log('NOTE it has no colour glyph for some of them: the engine leaves those as text');

  // The caret, leftwards a cluster at a time. The browser's own field moves it; the engine draws it.
  let expected = TEXT.length;
  for (let i = 0; i < CLUSTERS.length; i++) {
    await p.keyboard.press('ArrowLeft');
    await p.waitForTimeout(400);
    expected -= CLUSTERS[CLUSTERS.length - 1 - i].length;
    const f = await field();
    if (f.start !== expected || f.end !== expected) errs.push(`CARET after ${i + 1} left: ${f.start}, expected ${expected}`);
    await settle(`emoji_caret_${i + 1}`);
  }

  // Backspace from the end: k, o, the flag, the family, the face.
  await p.keyboard.press('End');
  let rest = TEXT;
  for (let i = 0; i < 5; i++) {
    await p.keyboard.press('Backspace');
    await p.waitForTimeout(500);
    rest = rest.slice(0, rest.length - CLUSTERS[CLUSTERS.length - 1 - i].length);
    const f = await field();
    if (f.value !== rest) errs.push(`BACKSPACE ${i + 1}: field holds ${JSON.stringify(f.value)}, expected ${JSON.stringify(rest)}`);
    await settle(`emoji_backspace_${i + 1}`);
  }

  await b.close();
  if (errs.length) { console.error('FAIL\n' + errs.join('\n')); process.exit(1); }
  console.log('ok: see', out);
})();
