// Compares the specimens (Sources/Specimens) with what Apple's SwiftUI made of them (apple_reference/shoot.sh): first where each
// marked view lies, then the pictures.
//
//   node valdi_swiftui/tools/compare_specimens.mjs <baseUrl> <shots> --out <dir> [--only <id or prefix>,…] [--light|--dark]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
//   shots     what shoot.sh packed, or `none` to only draw our own
//   --out     gets <scheme>/<id>.png and .json of ours, and pairs/<scheme>/<id>.png: Apple's, ours, and how they differ
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Session, decodePng, launchBrowser } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const take = name => { const at = args.indexOf(name); return at < 0 ? undefined : args.splice(at, 2)[1]; };
const has = name => { const at = args.indexOf(name); return at >= 0 && !!args.splice(at, 1); };
const out = take('--out'), only = take('--only')?.split(','), lightOnly = has('--light'), darkOnly = has('--dark');
const [baseUrl, shots] = args;
if (!baseUrl || !shots || !out) {
  console.error('usage: node compare_specimens.mjs <baseUrl> <shots|none> --out <dir> [--only <id>,…] [--light|--dark]');
  process.exit(2);
}
const reference = shots === 'none' ? undefined : shots;
// The window of the simulator, with the status bar and the home indicator that a page has none of.
const window_ = { width: 402, height: 874, touch: true, scale: 3 }, safe = '62,0,34,0';
const schemes = ['light', 'dark'].filter(scheme => (scheme === 'light' ? !darkOnly : !lightOnly));

const browser = await launchBrowser();
async function show(id, scheme) {
  const session = await Session.open(browser, baseUrl, window_, {
    query: `safe=${safe}`, settles: false, appLaunch: { options: ['--specimen', id] }, prepare: page => page.emulateMedia({ colorScheme: scheme }),
  });
  const line = await session.waitFor(async () => session.logs.find(entry => entry.text.includes('places {')), 60000, 100, `the places of ${id}`);
  return { session, places: JSON.parse(line.text.slice(line.text.indexOf('{'))) };
}

const asking = await Session.open(browser, baseUrl, window_, { settles: false, appLaunch: { options: ['--specimen', 'list'] } });
const list = (await asking.waitFor(async () => asking.logs.find(entry => entry.text.startsWith('specimens ')), 60000, 100, 'the list')).text.slice(10).trim().split(' ');
await asking.close();
const ids = list.filter(id => !only || only.some(asked => id === asked || id.startsWith(asked)));
const summary = [];
const work = schemes.flatMap(scheme => ids.map(id => ({ scheme, id })));
for (const scheme of schemes) for (const folder of [scheme, `pairs/${scheme}`]) mkdirSync(join(out, folder), { recursive: true });

async function compare({ scheme, id }) {
  const file = join(out, scheme, id);
  let session, places;
  try {
    ({ session, places } = await show(id, scheme));
    writeFileSync(`${file}.json`, JSON.stringify(places));
    writeFileSync(`${file}.png`, await session.page.screenshot({ timeout: 170000 }));
    const bad = session.badLogs();
    if (bad.length) console.log(`${scheme} ${id}: ${bad.slice(0, 3).join(' | ')}`);
  } catch (error) {
    console.log(`FAIL ${scheme} ${id}: ${String(error).slice(0, 300)}`);
    return;
  } finally {
    await session?.close();
  }
  const theirs = reference && join(reference, scheme, id);
  if (!theirs || !existsSync(`${theirs}.json`)) return;
  const wanted = JSON.parse(readFileSync(`${theirs}.json`, 'utf8'));
  const rows = [];
  for (const name of new Set([...Object.keys(wanted), ...Object.keys(places)])) {
    const [a, b] = [wanted[name], places[name]];
    if (!a || !b) { rows.push({ name, off: 999, text: a ? 'missing in ours' : 'only in ours' }); continue; }
    const off = a.map((value, i) => +(b[i] - value).toFixed(2));
    rows.push({ name, off: Math.max(...off.map(Math.abs)), text: `x ${off[0]}  y ${off[1]}  w ${off[2]}  h ${off[3]}   (Apple ${a.join(' ')})` });
  }
  rows.sort((a, b) => b.off - a.off);
  const difference = pair(`${theirs}.png`, `${file}.png`, join(out, 'pairs', scheme, `${id}.png`));
  summary.push({ scheme, id, worst: rows[0]?.off ?? 0, difference, rows });
}

/** Both pictures and their difference side by side; returns how much a pixel is off on average, of 255. */
function pair(theirs, ours, into) {
  if (!existsSync(theirs)) return undefined;
  const [a, b] = [theirs, ours].map(path => decodePng(readFileSync(path)));
  if (a.width !== b.width || a.height !== b.height) return undefined;
  let sum = 0;
  const count = a.width * a.height;
  for (let i = 0; i < count; i += 1) for (let c = 0; c < 3; c += 1) sum += Math.abs(a.pixels[i * a.channels + c] - b.pixels[i * b.channels + c]);
  execFileSync('python3', ['-I', join(import.meta.dirname, 'pair_pictures.py'), theirs, ours, into]);
  return +(sum / count / 3).toFixed(2);
}

const lanes = Array.from({ length: 2 }, async () => { while (work.length) await compare(work.shift()); });
await Promise.all(lanes);
await browser.close();
if (reference) {
  summary.sort((a, b) => b.worst - a.worst);
  const lines = summary.flatMap(({ scheme, id, worst, difference, rows }) => [`## ${id} (${scheme}): worst ${worst} pt, pictures ${difference} of 255`, ...rows.filter(row => row.off >= 0.5).map(row => `  ${row.name}: ${row.text}`), '']);
  writeFileSync(join(out, 'report.txt'), lines.join('\n'));
  for (const { scheme, id, worst, difference } of summary) console.log(`${String(worst).padStart(7)} pt  ${String(difference).padStart(6)}  ${id} ${scheme}`);
}
