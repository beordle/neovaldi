// node tools/materials/make_material_marks.mjs
//
// Writes `src/materials/materialMarks.ts`: the words that are pressed into the materials, as `data:`
// URLs of pictures whose alpha is the mark, as the `material` effect takes it. Drawn in Chromium with
// the page's own font.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';

const SCALE = 2.5;
const CARD = [330, 214];
const BUTTON = [150, 92];
const NAMES = { cotton: '棉纸', ink: '墨', ceramic: '陶瓷', metal: '金属', rubber: '软胶', leather: '皮革', velvet: '丝绒', foil: '镭射箔' };

const font = readFileSync(new URL('../../web/fonts/NotoSansSC-UI.otf', import.meta.url)).toString('base64');
const browser = await launchBrowser();
const page = await browser.newPage();
const marks = await page.evaluate(
  async ({ font, SCALE, CARD, BUTTON, NAMES }) => {
    document.fonts.add(await new FontFace('ui', `url(data:font/otf;base64,${font})`, { weight: '400 900' }).load());
    const drawn = ([width, height], draw) => {
      const canvas = document.createElement('canvas');
      canvas.width = width * SCALE;
      canvas.height = height * SCALE;
      const c = canvas.getContext('2d');
      c.scale(SCALE, SCALE);
      // Slopes, not cliffs: what is pressed in has sides.
      c.filter = 'blur(1.1px)';
      draw(c, width, height);
      return canvas.toDataURL('image/webp', 0.8);
    };
    const cards = Object.entries(NAMES).map(([key, name]) => [
      key,
      drawn(CARD, (c, _, height) => {
        c.font = '900 50px ui';
        c.letterSpacing = '3px';
        c.fillText(name, 47, height - 71);
        c.font = '700 11.5px ui';
        c.letterSpacing = '3.4px';
        c.fillText(key.toUpperCase(), 50, height - 49);
      }),
    ]);
    const save = drawn(BUTTON, (c, width, height) => {
      c.font = '800 19px ui';
      c.textAlign = 'center';
      c.letterSpacing = '4px';
      c.fillText('保存', width / 2 + 2, height / 2 + 7);
    });
    return [...cards, ['save', save]];
  },
  { font, SCALE, CARD, BUTTON, NAMES },
);
await browser.close();
const lines = marks.map(([name, url]) => `  ${name}: '${url}',`);
writeFileSync(
  fileURLToPath(new URL('../../valdi_tsx_app/src/materials/materialMarks.ts', import.meta.url)),
  `/** The words that are pressed into the materials. Made by tools/materials/make_material_marks.mjs. */\nexport const MATERIAL_MARKS = {\n${lines.join('\n')}\n} as const;\n`,
);
console.log(`${marks.length} marks, ${Math.round(lines.join('').length / 1024)} KiB`);
