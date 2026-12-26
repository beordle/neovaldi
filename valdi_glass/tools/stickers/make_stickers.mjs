// node tools/stickers/make_stickers.mjs [--preview <dir>]
//
// Draws the puffy stickers (`src/stickers/Stickers.ts`) in Chromium, each with its relief, which the
// `puffy` effect lights. Writes them to `src/stickers/stickerPictures.ts` as `data:` URLs; with
// --preview, as one picture in <dir>.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';

const preview = process.argv[2] === '--preview' ? process.argv[3] : undefined;
const browser = await launchBrowser();
const page = await browser.newPage({ viewport: { width: 1100, height: 720 } });
await page.addScriptTag({ path: fileURLToPath(new URL('draw_stickers.js', import.meta.url)) });
const stickers = await page.evaluate(() => window.drawStickers());
if (preview !== undefined) {
  await page.setContent(`<body style="margin:0;background:#4a4468">${stickers.map(([, art, relief]) => `<img src="${art}" width=175><img src="${relief}" width=88>`).join('')}`);
  await page.screenshot({ path: join(preview, 'stickers.png') });
} else {
  const lines = stickers.map(([name, art, relief]) => `  ${name}: {\n    art: '${art}',\n    relief: '${relief}',\n  },`);
  writeFileSync(
    fileURLToPath(new URL('../../valdi_tsx_app/src/stickers/stickerPictures.ts', import.meta.url)),
    `/** The puffy stickers, each with how it bulges. Made by tools/stickers/make_stickers.mjs. */\nexport const STICKER_PICTURES = {\n${lines.join('\n')}\n} as const;\n`,
  );
  console.log(`${stickers.length} stickers, ${Math.round(lines.join('').length / 1024)} KiB`);
}
await browser.close();
