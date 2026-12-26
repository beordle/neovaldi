/**
 * The effect lab (tools/effect_lab.mjs), on a copy of the packages' directory tree: every package
 * is drawn without a complaint, a slider, a choice, the pointer and a tilt change the picture, and saving a shader shows it, or what
 * is wrong with it by the author's own lines, without anything being asked for.
 *
 *   node tools/visual/effect_lab_check.mjs [outDir]
 */
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser, sleep } from './smoke_lib.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const outDir = process.argv[2] ?? '/tmp/effect_lab_check';
fs.mkdirSync(outDir, { recursive: true });
// A copy, since the check edits a shader.
const copy = fs.mkdtempSync(path.join(os.tmpdir(), 'effect-lab-'));
for (const part of ['effects', 'shaders', 'web', 'tools/effect_lab', 'tools/effect_lab.mjs', 'tools/effect_packages.mjs', 'valdi_tsx_app/src/theme/samplePictures.ts', 'valdi_tsx_app/src/packs/cardPictures.ts']) {
  fs.cpSync(path.join(root, part), path.join(copy, part), { recursive: true, verbatimSymlinks: true, filter: (from) => !from.endsWith('/web/wasm') });
}
const PORT = 8794;
const server = spawn(process.execPath, [path.join(copy, 'tools/effect_lab.mjs'), String(PORT)], { stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((resolve) => server.stdout.once('data', resolve));

const failures = [];
const expect = (ok, what) => { if (!ok) failures.push(what); };
const browser = await launchBrowser();
try {
  const page = await browser.newPage({ viewport: { width: 1000, height: 760 } });
  page.on('pageerror', (error) => failures.push(error.message));
  const ready = () => page.waitForSelector('html[data-ready]', { state: 'attached', timeout: 30000 });
  const problems = () => page.locator('#problems').textContent();
  const picture = async () => {
    await sleep(300);
    await page.waitForSelector('html[data-measured]', { state: 'attached', timeout: 30000 });
    return page.locator('#canvas').screenshot();
  };
  await page.goto(`http://localhost:${PORT}`);
  await ready();
  for (const name of await page.locator('#effect option').evaluateAll((all) => all.map((o) => o.value))) {
    if (await page.locator('#effect').inputValue() !== name) {
      await Promise.all([page.waitForEvent('load'), page.selectOption('#effect', name)]);
      await ready();
    }
    expect(await problems() === '', `${name}: ${await problems()}`);
    await page.waitForFunction(() => document.getElementById('cost').textContent !== '', null, { timeout: 30000 });
    await page.screenshot({ path: path.join(outDir, `${name}.png`) });
  }

  await Promise.all([page.waitForEvent('load'), page.selectOption('#effect', 'holo_card')]);
  await ready();
  const card = await picture();
  await page.locator('select[name=finish]').selectOption('gold');
  const gold = await picture();
  expect(!card.equals(gold), 'the choice changed nothing');
  expect((await page.locator('#code').textContent()).includes('finish="gold"'), 'the code does not say what was chosen');
  const box = await page.locator('#canvas').boundingBox();
  await page.mouse.move(box.x + box.width * 0.3, box.y + box.height * 0.3);
  expect(!gold.equals(await picture()), 'the pointer over it changed nothing');
  await page.mouse.move(2, 2);
  expect(gold.equals(await picture()), 'the pointer left and it is not as before');
  await page.locator('input[name=tilt0]').fill('0.7');
  expect(!gold.equals(await picture()), 'the tilt changed nothing');
  await page.screenshot({ path: path.join(outDir, 'holo-gold.png') });

  await Promise.all([page.waitForEvent('load'), page.selectOption('#effect', 'dissolve')]);
  await ready();
  const before = await picture();
  await page.locator('input[name=progress]').fill('0.5');
  const half = await picture();
  expect(!before.equals(half), 'the slider changed nothing');
  expect((await page.locator('#code').textContent()).includes('progress={0.5}'), 'the code does not say what the slider does');
  await page.screenshot({ path: path.join(outDir, 'dissolve-half.png') });

  const shader = path.join(copy, 'effects/dissolve/effect.wgsl');
  const good = fs.readFileSync(shader, 'utf8');
  const save = async (text) => {
    await Promise.all([page.waitForEvent('load', { timeout: 10000 }), fs.promises.writeFile(shader, text)]);
    await ready();
  };
  await save(good.replace('let light =', 'let light = vec3<f32>(0.0, 0.4, 0.0) +'));
  expect(await page.locator('input[name=progress]').inputValue() === '0.5', 'the slider went back when the shader was saved');
  expect(!half.equals(await picture()), 'the saved shader is not shown');
  await save(good.replace('let light =', 'let light = nonsense +'));
  const line = good.split('\n').findIndex((text) => text.includes('let light =')) + 1;
  expect((await problems()).includes(`effect.wgsl:${line}:`), `the error is not at line ${line}: ${await problems()}`);
  await page.screenshot({ path: path.join(outDir, 'broken.png') });
} catch (error) {
  failures.push(error.message);
}
await browser.close();
server.kill();
fs.rmSync(copy, { recursive: true });
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('effect_lab_check: OK');
