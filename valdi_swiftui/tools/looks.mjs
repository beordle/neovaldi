// Whether materials and controls still look as they do on a phone with iOS 26. The numbers were read
// off its screenshots, three pixels to a point, and are compared with the demo's page `--looks`.
//
//   node valdi_swiftui/tools/looks.mjs <baseUrl> [--out <dir>]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshot goes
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
const session = await Session.open(browser, args[0], { width: 393, height: 440, touch: true, scale }, { appLaunch: { options: ['--looks'] } });
const tree = await session.tree();
const { width, channels, pixels } = decodePng(await session.page.screenshot(outDir ? { path: `${outDir}/looks.png` } : {}));
const logs = session.badLogs();
await browser.close();

const box = name => {
  const node = tree.find(node => node.id === name);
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
check('the page complains of nothing', logs.length === 0, logs.length ? logs.join('; ') : 'nothing', 'nothing');
process.exit(failed ? 1 : 0);
