// Whether blend modes, masks and color effects give the colors that they stand for. The demo's page
// `--gallery compositing` lays them over six colors; here each is reckoned from its definition.
//
//   node valdi_swiftui/tools/compositing.mjs <baseUrl> [--out <dir>] [--webgl2]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   --out     where the screenshot goes
//   --webgl2  as in a browser that has no WebGPU
import { Session, decodePng, launchBrowser } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const at = args.indexOf('--out');
const outDir = at >= 0 ? args.splice(at, 2)[1] : undefined;
const lacksWebGPU = args.includes('--webgl2') && args.splice(args.indexOf('--webgl2'), 1).length > 0;
if (!args[0]) {
  console.error('usage: node compositing.mjs <baseUrl> [--out <dir>] [--webgl2]');
  process.exit(2);
}
const scale = 2;
const browser = await launchBrowser();
const session = await Session.open(browser, args[0], { width: 393, height: 520, touch: true, scale }, {
  appLaunch: { options: ['--gallery', 'compositing'] },
  prepare: context => (lacksWebGPU ? context.addInitScript(() => Object.defineProperty(Navigator.prototype, 'gpu', { get: () => undefined })) : undefined),
});
const tree = await session.tree();
const { width, channels, pixels } = decodePng(await session.page.screenshot(outDir ? { path: `${outDir}/compositing.png` } : {}));
const logs = session.badLogs();
await browser.close();

// The page blends in Display P3; the screenshot is sRGB again.
const linear = value => Math.sign(value) * (Math.abs(value) <= 0.04045 ? Math.abs(value) / 12.92 : ((Math.abs(value) + 0.055) / 1.055) ** 2.4);
const encoded = value => Math.sign(value) * (Math.abs(value) <= 0.0031308 ? Math.abs(value) * 12.92 : 1.055 * Math.abs(value) ** (1 / 2.4) - 0.055);
const turned = (color, rows) => rows.map(row => encoded(row.reduce((sum, part, i) => sum + part * linear(color[i]), 0)));
const toDisplay = color => turned(color, [[0.822462, 0.177538, 0], [0.033194, 0.966806, 0], [0.017083, 0.072397, 0.91052]]);
const toScreenshot = color => turned(color, [[1.22494, -0.22494, 0], [-0.042057, 1.042057, 0], [-0.019638, -0.078636, 1.098274]]);
const clamped = color => color.map(value => Math.min(1, Math.max(0, value)));

const rgb = hex => toDisplay([hex >> 16, (hex >> 8) & 255, hex & 255].map(value => value / 255));
const backs = [0xff3b30, 0xffcc00, 0x34c759, 0x007aff, 0x808080, 0xe0e0e0].map(rgb);
const [orange, violet, page] = [rgb(0xff9500), rgb(0x5856d6), [0.1, 0.1, 0.1]];

// The blend functions of the W3C's "Compositing and Blending", on what a display is sent.
const lum = c => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
const sat = c => Math.max(...c) - Math.min(...c);
const withLum = (c, l) => {
  const moved = c.map(value => value + l - lum(c));
  const [least, most] = [Math.min(...moved), Math.max(...moved)];
  if (least < 0) return moved.map(value => l + ((value - l) * l) / (l - least));
  if (most > 1) return moved.map(value => l + ((value - l) * (1 - l)) / (most - l));
  return moved;
};
const withSat = (c, s) => c.map(value => (sat(c) > 0 ? ((value - Math.min(...c)) * s) / sat(c) : 0));
const each = f => (b, s) => b.map((value, i) => f(value, s[i]));
const hard = (b, s) => (s <= 0.5 ? 2 * b * s : 1 - 2 * (1 - b) * (1 - s));
const blends = {
  normal: (b, s) => s,
  sourceAtop: (b, s) => s,
  multiply: each((b, s) => b * s),
  screen: each((b, s) => b + s - b * s),
  overlay: each((b, s) => hard(s, b)),
  darken: each(Math.min),
  lighten: each(Math.max),
  colorDodge: each((b, s) => (b === 0 ? 0 : s >= 1 ? 1 : Math.min(1, b / (1 - s)))),
  colorBurn: each((b, s) => (b >= 1 ? 1 : s <= 0 ? 0 : 1 - Math.min(1, (1 - b) / s))),
  softLight: each((b, s) => (s <= 0.5 ? b - (1 - 2 * s) * b * (1 - b) : b + (2 * s - 1) * ((b <= 0.25 ? ((16 * b - 12) * b + 4) * b : Math.sqrt(b)) - b))),
  hardLight: each(hard),
  difference: each((b, s) => Math.abs(b - s)),
  exclusion: each((b, s) => b + s - 2 * b * s),
  hue: (b, s) => withLum(withSat(s, sat(b)), lum(b)),
  saturation: (b, s) => withLum(withSat(b, sat(s)), lum(b)),
  color: (b, s) => withLum(s, lum(b)),
  luminosity: (b, s) => withLum(b, lum(s)),
  destinationOver: b => b,
};
const mix = (a, b, part) => a.map((value, i) => value + (b[i] - value) * part);
const gray = c => 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];

let failed = 0;
const boxes = Object.fromEntries(tree.filter(node => node.id).map(node => [node.id, node]));
/** The color in the middle of a swatch, `down` points below the top, as it should be. */
function color(name, i, down, wanted, tolerance = 3) {
  const box = boxes[name];
  const at = (Math.round((box.y + down) * scale) * width + Math.round((box.x + (i + 0.5) * 14) * scale)) * channels;
  const found = [0, 1, 2].map(k => pixels[at + k]);
  const right = clamped(toScreenshot(clamped(wanted))).map(value => Math.round(255 * value));
  if (found.every((value, k) => Math.abs(value - right[k]) <= tolerance)) return;
  failed += 1;
  console.log(`FAIL  ${name}, color ${i}, ${down} points down: ${found.join(' ')}, not ${right.join(' ')}`);
}
backs.forEach((back, i) => {
  for (const [name, blend] of Object.entries(blends)) {
    color(name, i, 9, blend(back, orange));
    color(name, i, 15, mix(back, blend(back, violet), 0.5));
  }
  color('destinationOut', i, 9, page);
  color('destinationOut', i, 15, mix(back, page, 0.5));
  color('plusDarker', i, 9, back.map((value, k) => value + orange[k] - 1));
  color('plusDarker', i, 15, back.map((value, k) => value + 0.5 * violet[k] - 0.5));
  color('plusLighter', i, 9, back.map((value, k) => value + orange[k]));
  color('plusLighter', i, 15, back.map((value, k) => value + 0.5 * violet[k]));
  const recolored = {
    brightness: back.map(value => value + 0.2),
    contrast: back.map(value => (value - 0.5) * 0.5 + 0.5),
    'more saturation': mix(Array(3).fill(gray(back)), back, 1.5),
    grayscale: mix(Array(3).fill(gray(back)), back, 0.01),
    colorInvert: back.map(value => 1 - value),
    colorMultiply: back.map((value, k) => value * orange[k]),
    luminanceToAlpha: page.map(value => value * (1 - gray(back))),
    mask: mix(page, back, [1, 1, 0.5, 0.5, 0, 0][i]),
    'no mask': page,
  };
  for (const [name, wanted] of Object.entries(recolored)) color(name, i, 12, wanted);
});
color('nested', 2, 12, mix(page, backs[2], 0.5));
color('nested', 3, 12, page);
// A blur leaves the middle of the first color as it is far from its edges, and the page under an opaque one does not show.
{
  const hue = name => pixels.subarray((Math.round((boxes[name].y + 1) * scale) * width + Math.round((boxes[name].x + 7) * scale)) * channels)[0];
  if (!(hue('blur') < 190 && hue('blur opaque') > 215)) {
    failed += 1;
    console.log(`FAIL  the edge of a blur is ${hue('blur')}, of an opaque one ${hue('blur opaque')}`);
  }
}
// What a normal distribution of `radius` points makes of a white square, along a line through its middle.
const erf = x => {
  const t = 1 / (1 + 0.3275911 * Math.abs(x));
  return Math.sign(x) * (1 - ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * Math.exp(-x * x));
};
for (const radius of [2, 8, 20]) {
  const box = boxes[`blur ${radius}`], half = box.w / 2;
  const share = d => (erf((half - d) / (radius * Math.SQRT2)) + erf((half + d) / (radius * Math.SQRT2))) / 2;
  let off = 0, step = 0, before;
  for (let px = -Math.min(half + 24, half + 3 * radius) * scale; px <= 0; px++) {
    const at = (Math.round((box.y + half) * scale) * width + Math.round((box.x + half) * scale + px)) * channels;
    const wanted = 255 * (0.1 + 0.9 * share((px + 0.5) / scale) * share(0));
    off = Math.max(off, Math.abs(pixels[at] - wanted));
    if (before) step = Math.max(step, Math.abs(pixels[at] - before.found - (wanted - before.wanted)));
    before = { found: pixels[at], wanted };
  }
  if (args.includes('--verbose')) console.log(`blur ${radius}: at most ${off.toFixed(1)} off, ${step.toFixed(1)} from one pixel to the next`);
  if (!(before && off <= 12 && step <= 3)) {
    failed += 1;
    console.log(`FAIL  a blur of ${radius} is ${off.toFixed(1)} off, and ${step.toFixed(1)} from one pixel to the next`);
  }
}
for (const log of logs) {
  failed += 1;
  console.log(`FAIL  the page says: ${log}`);
}
console.log(failed ? `${failed} failed` : 'ok  every color is what it stands for');
process.exit(failed ? 1 : 0);
