// node tools/treasures/make_treasure_pictures.mjs [--preview <dir>]
//
// Draws what is struck and laid into the treasures (`src/treasures/Treasures.ts`) in Chromium: of
// each the art, and a relief whose red is how high the front stands and whose green the back, as the
// `minted` effect takes them. Writes `src/treasures/treasurePictures.ts` as `data:` URLs; with
// --preview, one picture of them all in <dir>.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';

const preview = process.argv[2] === '--preview' ? process.argv[3] : undefined;
const browser = await launchBrowser();
const page = await browser.newPage({ viewport: { width: 1100, height: 900 } });
await page.addScriptTag({ path: fileURLToPath(new URL('draw_treasures.js', import.meta.url)) });
const treasures = await page.evaluate(() => window.drawTreasures());
if (preview !== undefined) {
  await page.setContent(`<body style="margin:0;background:#4a4468">${treasures.map(([, { art, relief }]) => `<img src="${art}" height=290>${relief ? `<img src="${relief}" height=290>` : ''}`).join('')}`);
  await page.screenshot({ path: join(preview, 'treasures.png') });
} else {
  const lines = treasures.map(([name, urls]) => `  ${name}: {\n${Object.entries(urls).map(([key, url]) => `    ${key}: '${url}',\n`).join('')}  },`);
  writeFileSync(
    fileURLToPath(new URL('../../valdi_tsx_app/src/treasures/treasurePictures.ts', import.meta.url)),
    `/** What is struck and laid into the treasures. Made by tools/treasures/make_treasure_pictures.mjs. */\nexport const TREASURE_PICTURES = {\n${lines.join('\n')}\n} as const;\n`,
  );
  console.log(`${treasures.length} pictures, ${Math.round(lines.join('').length / 1024)} KiB`);
}
await browser.close();
