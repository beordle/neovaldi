// Whether materials and controls still look as they do on a phone with iOS 26 and 27. The numbers were
// read off its screenshots, three pixels to a point, and are compared with the demo's page `--looks`,
// and in light colors with `--looks-light`, also with a whole window of rows.
//
//   node valdi_swiftui/tools/looks.mjs <baseUrl> [--out <dir>]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshots go
import { Session, decodePng, launchBrowser } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const at = args.indexOf('--out');
const outDir = at >= 0 ? args.splice(at, 2)[1] : undefined;
if (!args[0]) {
  console.error('usage: node looks.mjs <baseUrl> [--out <dir>]');
  process.exit(2);
}

const scale = 3;
const browser = await launchBrowser();
const logs = [];
let tree, width, channels, pixels;
async function open(name, size, options, query) {
  const session = await Session.open(browser, args[0], { ...size, touch: true, scale }, { query, appLaunch: { options } });
  tree = await session.tree();
  ({ width, channels, pixels } = decodePng(await session.page.screenshot(outDir ? { path: `${outDir}/${name}.png` } : {})));
  logs.push(...session.badLogs());
  await session.page.close();
}

const box = name => {
  const node = tree.find(node => node.id === name) ?? tree.find(node => node.name?.startsWith(name));
  if (!node) throw new Error(`Nothing is called "${name}": ${tree.map(node => node.id || node.name).join(', ')}`);
  return { x: Math.round(node.x * scale), y: Math.round(node.y * scale), w: Math.round(node.w * scale), h: Math.round(node.h * scale) };
};
const pixel = (x, y) => [0, 1, 2].map(i => pixels[(y * width + x) * channels + i]);
const hex = color => color.map(value => value.toString(16).padStart(2, '0')).join('');

let failed = 0;
function check(what, isRight, found, wanted) {
  if (!isRight) failed += 1;
  console.log(`${isRight ? 'ok  ' : 'FAIL'}  ${what}: ${found}, on the phone ${wanted}`);
}
/** The color `down` pixels below the top of an element, a part of its width from its left. */
function color(name, down, wanted, tolerance = 6, part = 0.6) {
  const { x, y, w } = box(name);
  const found = pixel(Math.round(x + w * part), y + down);
  const isRight = found.every((value, i) => Math.abs(value - parseInt(wanted.slice(2 * i, 2 * i + 2), 16)) <= tolerance);
  check(`${name}, ${down} px down`, isRight, hex(found), wanted);
}
/** How bright the edge of a pane is, going in from its top or its bottom. */
function edge(name, side, wanted, tolerance = 14) {
  const { x, y, w, h } = box(name);
  const found = wanted.map((_, i) => pixel(Math.round(x + w * 0.6), side === 'top' ? y + i : y + h - 1 - i)[0]);
  check(`${name}, in from the ${side}`, found.every((value, i) => Math.abs(value - wanted[i]) <= tolerance), found.join(' '), wanted.join(' '));
}
/** The size of what is drawn in an element, in points. */
function ink(name, wanted, tolerance) {
  const { x, y, w, h } = box(name);
  let [left, right, top, bottom] = [Infinity, -1, Infinity, -1];
  for (let py = y; py < y + h; py += 1) {
    for (let px = x; px < x + w; px += 1) {
      if (pixel(px, py)[0] < 128) continue;
      [left, right, top, bottom] = [Math.min(left, px), Math.max(right, px), Math.min(top, py), Math.max(bottom, py)];
    }
  }
  const found = [(right - left + 1) / scale, (bottom - top + 1) / scale];
  check(`${name}, drawn size`, found.every((value, i) => Math.abs(value - wanted[i]) <= tolerance), found.map(value => value.toFixed(1)).join(' x '), wanted.join(' x '));
}

await open('looks', { width: 393, height: 440 }, ['--looks']);
color('glass on black', 66, '202020');
edge('glass on black', 'top', [0x63, 0x4f, 0x3f, 0x2d, 0x2a, 0x28, 0x27, 0x26]);
color('glass on gray', 66, '303136');
edge('glass on gray', 'top', [0x77, 0x5f, 0x50, 0x3b, 0x3c, 0x3b, 0x38, 0x37]);
edge('glass on gray', 'bottom', [0x73, 0x5f, 0x4c, 0x3a, 0x38, 0x36, 0x37, 0x36]);
color('segments', 48, '1c1c1e');
color('blue', 30, '0090ff', 3);
ink('plus', [32.8, 32.8], 1.2);
{
  const { x, y, w, h } = box('divider');
  const column = Array.from({ length: h }, (_, i) => pixel(Math.round(x + w / 2), y + i)[0]);
  const lines = column.filter(value => value > 0x2c);
  check('divider', lines.length === 1 && Math.abs(lines[0] - 0x3e) <= 6, `${lines.length} px of ${lines.map(value => value.toString(16))}`, '1 px of 3e');
}

await open('looks-light', { width: 402, height: 600 }, ['--looks-light']);
/** What lies along the edges of a pane, from outside to inside: `out` pixels before it are the first. */
function outline(name, side, out, wanted, tolerance = 12, channel = 0) {
  const { x, y, w, h } = box(name);
  const [across, down] = [Math.round(x + w * 0.6), Math.round(y + h / 2)];
  const at = i => ({ top: [across, y + i], bottom: [across, y + h - 1 - i], left: [x + i, down], right: [x + w - 1 - i, down] })[side];
  const found = wanted.map((_, i) => pixel(...at(i - out))[channel]);
  check(`${name}, ${side}`, found.every((value, i) => Math.abs(value - wanted[i]) <= tolerance), found.join(' '), wanted.join(' '));
}
outline('glass on white', 'top', 2, [241, 229, 255, 255, 255, 255]);
outline('glass on white', 'bottom', 3, [252, 236, 227, 255, 255, 255]);
outline('glass on white', 'left', 2, [218, 176, 246, 249], 22);
outline('glass on white', 'right', 2, [216, 176, 246, 249], 24);
color('glass on white', 72, 'fdfdfd', 3);
outline('glass on dark', 'top', 0, [220, 203, 187, 170, 168, 166, 164], 14);
color('glass on dark', 72, '9e9e9e', 8);
color('glass on sand', 72, 'd8ce9e', 8);
color('prominent', 72, '0887fe', 14);
// Off, before its knob ends and after.
color('switch', 42, 'c5c5c7', 3, 0.85);
color('switch', 42, 'ffffff', 3, 0.3);

await open('looks-light-form', { width: 402, height: 874 }, ['--looks-light', 'form'], 'safe=62,0,34,0');
/** Where something begins and ends, in points. */
function place(what, found, wanted, tolerance = 0.7) {
  check(what, found.every((value, i) => Math.abs(value - wanted[i]) <= tolerance), found.map(value => value.toFixed(1)).join(' '), wanted.join(' '));
}
/** The stretches of a row or a column of pixels that are as `is` wants. */
function runs(length, at, is) {
  const found = [];
  for (let i = 0; i < length; i += 1) {
    if (!is(at(i))) continue;
    const last = found.at(-1);
    if (last && last[1] === i) last[1] = i + 1; else found.push([i, i + 1]);
  }
  return found.map(run => run.map(value => value / scale));
}
const isLine = ([red, green, blue]) => Math.abs(red - 230) <= 4 && Math.abs(green - 230) <= 4 && Math.abs(blue - 232) <= 4;
const cards = runs(790 * scale, y => pixel(40 * scale, y), ([red, green, blue]) => red > 252 || green < 240 || blue < 244).filter(([top, bottom]) => top > 160 && bottom - top > 20);
place('cards begin and end', cards.slice(0, 2).flat(), [168, 374.3, 409.3, 463.3], 1.5);
place('sides of a card', runs(width, x => pixel(x, 300 * scale), color => color[0] > 252).slice(0, 1).map(([left]) => left), [16]);
{
  const { y: top, h } = box('无线局域网'), y = top + h + 1;
  const thick = runs(20, i => pixel(200 * scale, y - 10 + i), isLine);
  place('line between rows, its thickness', thick.map(([from, to]) => to - from), [1], 0.1);
  place('line between rows, its ends', runs(width, x => pixel(x, y), isLine).flat(), [76, 366]);
  place('height of a row', [h / scale], [52.3]);
}
{
  const { y, h } = box('需要检查');
  const isRed = ([red, , blue]) => red > 240 && blue < 120;
  // Above the digit, and left of it.
  place('a badge, its end', [runs(width, x => pixel(x, Math.round(y + h / 2)), isRed).at(-1)[1]], [344]);
  const from = runs(width, x => pixel(x, Math.round(y + h / 2)), isRed)[0][0];
  place('a badge, 4 points in', runs(h, i => pixel(Math.round((from + 4) * scale), y + i), isRed).map(([top, bottom]) => bottom - top), [17.9], 1);
}
const field = runs(width, x => pixel(x, 822 * scale), color => color[0] < 205);
place('the search field, its sides', [field[0][0], field.at(-1)[1]], [28, 374], 1);
check('the pages complain of nothing', logs.length === 0, logs.length ? logs.join('; ') : 'nothing', 'nothing');
await browser.close();
process.exit(failed ? 1 : 0);
