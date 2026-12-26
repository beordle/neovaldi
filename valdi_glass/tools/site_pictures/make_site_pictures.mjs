// node tools/site_pictures/make_site_pictures.mjs [--preview <dir>] [name...]
//
// Draws the pages of the made-up sites (`src/sites/Sites.ts`): a scene of `scenes.glsl` with a page
// set over it, in Chromium. Writes them to `src/sites/sitePictures.ts`, as JPEGs in `data:` URLs;
// with --preview, to PNGs in <dir> and only those named.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const preview = args[0] === '--preview' ? args[1] : undefined;
const only = preview === undefined ? [] : args.slice(2);

const WIDTH = 320;
const HEIGHT = 480;
/** Pixels to a point of the page. */
const SCALE = 1.5;
/** Pictures each scene is the average of. */
const PASSES = 6;
const QUALITY = 84;

/** One page: its scene, what is written on it, and in which ink. */
const PAGES = [
  { name: 'halden', scene: 0, ink: '#4a1d10', head: 'Objects<br>for slow<br>rooms', small: 'Halden — 家具与器物', button: '看新系列', foot: ['24 件', '¥ 1,280 起'] },
  { name: 'noct', scene: 1, ink: '#fff3ea', head: 'Hear the<br>dark.', small: 'NOCT One 无线音箱', button: '预订', foot: ['40 小时', '360° 声场'] },
  { name: 'ambre', scene: 2, ink: '#3d1a0a', head: 'Ambre<br>No. 7', small: 'Ambre — 琥珀与雪松', button: '试一支', foot: ['50 ml', '¥ 680'], serif: true },
  { name: 'petal', scene: 3, ink: '#fff0f2', head: 'In full<br>bloom', small: 'Petale 花房 · 每周一束', button: '订一季', foot: ['周五送达', '¥ 99 / 束'], serif: true },
  { name: 'orbit', scene: 4, ink: '#efeaff', head: 'Beyond<br>the ring', small: 'Orbita 天文馆 · 夜场', button: '选座', foot: ['19:30', '圆顶厅'] },
  { name: 'sable', scene: 5, ink: '#fff3e4', head: 'Sleep<br>under<br>nothing', small: 'Sable 沙漠营地', button: '看空房', foot: ['12 顶帐篷', '10 月 — 4 月'], serif: true },
  { name: 'flux', scene: 6, ink: '#12121c', head: 'Ideas,<br>melted.', small: 'Fluxa — 会思考的画布', button: '免费开始', foot: ['0 行代码', '3 分钟上线'] },
  { name: 'citro', scene: 7, ink: '#143d1c', head: 'Squeeze<br>the day', small: 'Citro 青柠气泡水', button: '来一箱', foot: ['0 糖', '¥ 6.5 / 罐'] },
  { name: 'kiln', scene: 8, ink: '#0d1f55', head: 'Fired<br>twice', small: 'Kiln & Co. 青花工坊', button: '逛窑口', foot: ['1,280 °C', '手工拉坯'], serif: true },
];

const css = `
  * { box-sizing: border-box; margin: 0 }
  body { width: ${WIDTH}px; height: ${HEIGHT}px; overflow: hidden; font: 500 10px/1.4 'Inter Display', 'WenQuanYi Zen Hei'; position: relative }
  canvas { position: absolute; inset: 0; width: 100%; height: 100% }
  nav { position: absolute; left: 20px; right: 20px; top: 18px; display: flex; gap: 12px; align-items: center; font-size: 10.5px }
  nav b { font-size: 13px; font-weight: 750; letter-spacing: -.02em; margin-right: auto }
  h1 { position: absolute; left: 18px; top: 52px; font-size: 57px; line-height: .93; font-weight: 640; letter-spacing: -.045em }
  .serif h1 { font-family: 'Bitstream Charter'; font-weight: 400; letter-spacing: -.035em; font-size: 60px }
  p { position: absolute; left: 20px; bottom: 62px; font-size: 12.5px }
  .row { position: absolute; left: 20px; right: 20px; bottom: 20px; display: flex; align-items: center; gap: 14px; font-size: 11px }
  .button { padding: 8px 16px; border-radius: 99px; font-weight: 600; font-size: 12px; margin-right: auto }
`;

/** Runs in the page: the scene, `passes` times with the pixel moved about, averaged into a canvas. */
function draw({ source, scene, width, height, passes }) {
  const gl = document.createElement('canvas').getContext('webgl2', { preserveDrawingBuffer: true });
  gl.canvas.width = width;
  gl.canvas.height = height;
  const program = gl.createProgram();
  const add = (type, text) => {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, text);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program, shader);
  };
  add(gl.VERTEX_SHADER, '#version 300 es\nvoid main() { gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0, 1); }');
  add(gl.FRAGMENT_SHADER, source);
  gl.linkProgram(program);
  gl.useProgram(program);
  gl.viewport(0, 0, width, height);
  gl.uniform2f(gl.getUniformLocation(program, 'uSize'), width, height);
  gl.uniform1i(gl.getUniformLocation(program, 'uScene'), scene);
  const sum = new Float32Array(width * height * 4);
  const pixels = new Uint8Array(sum.length);
  for (let i = 0; i < passes; i++) {
    gl.uniform2f(gl.getUniformLocation(program, 'uShift'), (i + 0.5) / passes - 0.5, ((i * 0.618) % 1) - 0.5);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
    for (let k = 0; k < sum.length; k++) sum[k] += pixels[k];
  }
  const canvas = document.querySelector('canvas');
  canvas.width = width;
  canvas.height = height;
  const image = new ImageData(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width * 4; x++) {
      // A little grain keeps the soft slopes from banding.
      image.data[y * width * 4 + x] = sum[(height - 1 - y) * width * 4 + x] / passes + Math.random() - 0.5;
    }
  }
  canvas.getContext('2d').putImageData(image, 0, 0);
}

const source = readFileSync(join(here, 'scenes.glsl'), 'utf8');
const browser = await launchBrowser();
const pictures = [];
for (const page of PAGES.filter(({ name }) => only.length === 0 || only.includes(name))) {
  const tab = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT }, deviceScaleFactor: SCALE });
  // What is written on the button is dark where the ink is light.
  const paper = page.ink >= '#8' ? '#17131a' : '#ffffff';
  await tab.setContent(`<style>${css}</style><body class="${page.serif ? 'serif' : ''}" style="color:${page.ink}"><canvas></canvas>
    <nav><b>${page.small.split(/[ —·]/)[0]}</b><span>作品</span><span>故事</span><span>购买</span></nav>
    <h1>${page.head}</h1><p>${page.small}</p>
    <div class="row"><span class="button" style="background:${page.ink};color:${paper}">${page.button}</span><span>${page.foot[0]}</span><span>${page.foot[1]}</span></div>`);
  await tab.evaluate(draw, { source, scene: page.scene, width: WIDTH * SCALE, height: HEIGHT * SCALE, passes: PASSES });
  if (preview !== undefined) {
    await tab.screenshot({ path: join(preview, `${page.name}.png`), timeout: 120000 });
  } else {
    pictures.push([page.name, (await tab.screenshot({ type: 'jpeg', quality: QUALITY, timeout: 120000 })).toString('base64')]);
  }
  await tab.close();
}
await browser.close();
if (preview === undefined) {
  const lines = pictures.map(([name, data]) => `  ${name}: 'data:image/jpeg;base64,${data}',`);
  writeFileSync(
    join(here, '../../valdi_tsx_app/src/sites/sitePictures.ts'),
    `/** The pages of the made-up sites, ${WIDTH} by ${HEIGHT} points each. Made by tools/site_pictures/make_site_pictures.mjs. */\nexport const SITE_PICTURES = {\n${lines.join('\n')}\n} as const;\n`,
  );
  console.log(`${pictures.length} pages, ${Math.round(lines.join('').length / 1024)} KiB`);
}
