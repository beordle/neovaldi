// node tools/site_pictures/make_card_pictures.mjs [--preview <dir>]
//
// Draws the pictures of the foil cards (`src/cards/Cards.ts`) from the scenes of `scenes.glsl`, in
// Chromium. Writes them to `src/cards/cardPictures.ts`, as JPEGs in `data:` URLs; with --preview, to
// JPEGs in <dir>.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';
import { drawScene } from './draw_scene.mjs';

const preview = process.argv[2] === '--preview' ? process.argv[3] : undefined;
const WIDTH = 355;
const HEIGHT = 509;
const QUALITY = 84;

/** The scene of each card, and how far up it is moved to stand in the middle. */
const PICTURES = [
  { name: 'arch', scene: 0, rise: 0.08 },
  { name: 'undertow', scene: 1, rise: 0.13 },
  { name: 'amber', scene: 2, rise: 0.14 },
  { name: 'bloom', scene: 3, rise: 0.1 },
  { name: 'ring', scene: 4, rise: 0.08 },
  { name: 'dunes', scene: 5, rise: 0.12 },
  { name: 'quicksilver', scene: 6, rise: 0.1 },
  { name: 'cobalt', scene: 8, rise: 0.1 },
];

const browser = await launchBrowser();
const pictures = [];
for (const { name, ...scene } of PICTURES) {
  const tab = await browser.newPage();
  await tab.setContent('<canvas></canvas>');
  await drawScene(tab, { ...scene, width: WIDTH, height: HEIGHT });
  const url = await tab.evaluate(quality => document.querySelector('canvas').toDataURL('image/jpeg', quality), QUALITY / 100);
  pictures.push([name, url]);
  await tab.close();
}
await browser.close();
if (preview !== undefined) {
  pictures.forEach(([name, url]) => writeFileSync(join(preview, `${name}.jpg`), Buffer.from(url.split(',')[1], 'base64')));
} else {
  const lines = pictures.map(([name, url]) => `  ${name}: '${url}',`);
  writeFileSync(
    fileURLToPath(new URL('../../valdi_tsx_app/src/cards/cardPictures.ts', import.meta.url)),
    `/** The pictures of the foil cards. Made by tools/site_pictures/make_card_pictures.mjs. */\nexport const CARD_PICTURES = {\n${lines.join('\n')}\n} as const;\n`,
  );
  console.log(`${pictures.length} pictures, ${Math.round(lines.join('').length / 1024)} KiB`);
}
