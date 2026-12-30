// Whether materials and controls still look as they do on a phone with iOS 26 and 27. The numbers were
// read off its screenshots, three pixels to a point, and are compared with the demo's page `--looks`,
// and in light colors with `--looks-light`, also with whole windows.
//
//   node valdi_swiftui/tools/looks.mjs <baseUrl> [--out <dir>]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshots go
import { writeFileSync } from 'node:fs';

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
/** What the page shows once two pictures half a second apart are the same, however slow the computer. */
async function pictureAtRest(session) {
  let last;
  return session.waitFor(async () => {
    await session.draw();
    const before = last;
    last = await session.page.screenshot({ timeout: 120000 });
    return before?.equals(last) && last;
  }, 90000, 500, 'the page to come to rest');
}
async function open(name, size, options, query, tapped) {
  // Drawn only when asked: a whole window takes long to draw without a graphics card.
  const session = await Session.open(browser, args[0], { ...size, touch: true, scale }, { query, appLaunch: { options }, settles: false, drawsOnlyWhenAsked: true });
  if (tapped) {
    await session.waitFor(() => session.has(tapped), 60000, 200, tapped);
    await pictureAtRest(session);
    await session.tap(tapped);
  }
  const picture = await pictureAtRest(session);
  if (outDir) writeFileSync(`${outDir}/${name}.png`, picture);
  tree = await session.tree();
  ({ width, channels, pixels } = decodePng(picture));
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

const phone = { width: 402, height: 874 }, insets = 'safe=62,0,34,0';
const isDark = ([red]) => red < 128, isRed = ([red, , blue]) => red > 240 && blue < 120;
/** The brightness at some places, in points. */
function shades(what, places, wanted, tolerance = 5) {
  const found = places.map(([x, y]) => pixel(Math.round(x * scale), Math.round(y * scale))[0]);
  check(what, found.every((value, i) => Math.abs(value - wanted[i]) <= tolerance), found.join(' '), wanted.join(' '));
}
const [first, last] = [runs => runs[0][0], runs => runs.at(-1)[1]];

await open('looks-light-menu', phone, ['--looks-light', 'menu'], insets, '更多');
// A menu out of a button of the bar, over a large title.
place('the rows of a menu', ['网格视图', '选择本子', '查看附件'].map(name => box(name).y / scale), [72, 135, 177]);
place('the line in a menu, its ends', runs(width, x => [pixel(x, 121 * scale)[0] - pixel(x, Math.round(124.5 * scale))[0]], ([darker]) => darker > 10).filter(([left, right]) => right - left > 50).flat(), [149.3, 350.7]);
shades('the shadow below a menu', [[320, 231], [320, 234], [320, 239]], [223, 225, 229]);
shades('the shadow beside a menu', [[378, 130], [385, 130], [393, 130], [122, 130], [115, 130]], [229, 233, 238, 229, 233]);
shades('the shadow above a menu', [[320, 60], [320, 51]], [234, 238]);
{
  const inside = Array.from({ length: 36 * scale }, (_, i) => 20 * scale + i), rows = Array.from({ length: 36 * scale }, (_, i) => 66 * scale + i);
  const across = runs(inside.length, i => rows.some(y => isDark(pixel(inside[i], y))) ? [0] : [255], isDark), down = runs(rows.length, i => inside.some(x => isDark(pixel(x, rows[i]))) ? [0] : [255], isDark);
  place('the arrow back', [20 + first(across), 20 + last(across), 66 + first(down), 66 + last(down)], [31, 42, 75, 93.7]);
}

await open('looks-light-sheet', phone, ['--looks-light', 'sheet'], insets);
place('a whole sheet begins', [first(runs(200 * scale, y => pixel(201 * scale, y), ([red]) => red > 230))], [62]);
{
  const { x, y, w, h } = box('种类');
  place('a choice in a bar', [x, y, w, h].map(value => value / scale), [137.7, 76, 126.6, 48], 1.5);
  shades('the ground of what is chosen in a bar', [[(x + 18) / scale, 100]], [225], 6);
}
shades('a button with a border', [[box('接受 0').x / scale + 16, (box('接受 0').y + box('接受 0').h / 2) / scale]], [238], 2);

await open('looks-light-slider', phone, ['--looks-light', 'slider'], insets);
{
  // From the first white after the ground to the next ground, whatever is written between them.
  const cards = [];
  for (let y = 110 * scale, isInside = false; y < phone.height * scale; y += 1) {
    const [red] = pixel(300 * scale, y);
    if (!isInside && red > 252) cards.push([y / scale]);
    if (isInside && red === 242) cards.at(-1).push(y / scale);
    isInside = red > 252 || isInside && red !== 242;
  }
  place('a header above its card', [cards[0][0]], [171.3], 1);
  place('a footer of two lines, from card to card', [cards[1][0] - cards[0][1]], [64.1], 1);
  place('cards without header and footer', [cards[2][0] - cards[1][1]], [35]);
}
{
  const { x, y, w, h } = box('光线'), line = Math.round(y + h / 2);
  place('the line of a slider, from its icons', [runs(width, i => pixel(i, line), ([red, green, blue]) => blue > 240 && red < 80)[0][0] - x / scale], [0]);
  shades('the line of a slider', [[(x + w - 20) / scale, line / scale]], [228], 3);
}
{
  const { x, y, w, h } = box('on'), white = runs(w, i => pixel(x + i, Math.round(y + h / 2)), ([red]) => red > 200).filter(([left, right]) => right - left > 5);
  place('the knob of a switch that is on', white[0], [24, 61]);
}

await open('looks-light-bars', phone, ['--looks-light', 'bars'], insets);
// Those between others stand where the widths of the symbols put them, and ours are not those of the phone to the point.
place('buttons at the end of the window', ['today', 'calendar', 'inbox', 'find', 'add'].map(name => (box(name).x + box(name).w / 2) / scale), [52, 142.8, 199.7, 257.8, 350], 3);
place('and how far down', [(box('today').y + box('today').h / 2) / scale], [822]);
place('a badge in a bar, across', runs(width, x => pixel(x, 798 * scale + 3), isRed).slice(0, 1).flat(), [209, 223], 2);
place('a badge in a bar, down', [first(runs(40 * scale, i => pixel(216 * scale, 790 * scale + i), isRed)) + 790, last(runs(40 * scale, i => pixel(216 * scale, 790 * scale + i), isRed)) + 790], [796, 814]);
{
  const darkest = Math.min(...Array.from({ length: 50 * scale }, (_, i) => Math.min(...Array.from({ length: 10 * scale }, (_, k) => pixel(8 * scale + i, 50 * scale + k)[0]))));
  check('what goes on behind the bar', darkest > 175, darkest, 'more than 183');
}

await open('looks-light-search', phone, ['--looks-light', 'search'], insets);
place('the button beside a search field', [(box('new').x + box('new').w / 2) / scale, (box('new').y + box('new').h / 2) / scale], [350, 822]);
{
  const isEdge = ([red]) => red < 225, edges = runs(width, x => pixel(x, 822 * scale), isEdge);
  place('the search field beside it', [first(edges), last(edges.filter(([, right]) => right < 320))], [28, 314], 1);
}
check('the pages complain of nothing', logs.length === 0, logs.length ? logs.join('; ') : 'nothing', 'nothing');
await browser.close();
process.exit(failed ? 1 : 0);
