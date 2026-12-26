// node tools/visual/packs_smoke.mjs <baseUrl> <outDir> [way...]
//
// Opens each pack of `?screen=packs` by its own gesture, with a finger, goes through its cards and
// turns the rare one over. A picture is left in <outDir> at every step. Names after <outDir> run
// those alone. Exits with 1 if any fails.
//
// In WebGL 2, which the software renderer draws many times as fast as WebGPU.
import { sleep, trySections } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/packs_smoke.mjs <baseUrl> <outDir> [way...]');
  process.exit(2);
}

async function slide(s, [x0, y0], [x1, y1], steps = 6) {
  for (let i = 1; i <= steps; i++) {
    await s.moveTo(x0 + ((x1 - x0) * i) / steps, y0 + ((y1 - y0) * i) / steps);
    await sleep(60);
  }
}

/** What is the same of every pack once it gives way: four cards go, two thrown and two tapped away, and the last turns over. */
async function goThrough(s, step) {
  const deadline = { withinMs: 6000 };
  await step('cards', () => s.find('下一张', deadline));
  for (const [dx, dy] of [[-150, -40], [140, 60]]) {
    await s.press(200, 480);
    await slide(s, [200, 480], [200 + dx, 480 + dy], 4);
    await s.release();
    await sleep(500);
  }
  await step('thrown');
  await s.tapAt(200, 480);
  await sleep(500);
  await s.tapAt(200, 480);
  await step('last', () => s.find('翻开', deadline));
  await s.tapAt(200, 480);
  await step('turning', () => s.find('再拆一包', deadline));
  await sleep(2500);
  await s.press(290, 360);
  await sleep(700);
  await step('rare');
  await s.release();
  await s.tap('再拆一包');
  await step('again', () => s.find('直接打开', deadline));
}

const ways = {
  撕开: async (s, step) => {
    await step('sealed', () => s.find('直接打开'));
    await s.press(80, 300);
    await slide(s, [80, 300], [130, 300], 4);
    await s.release();
    await sleep(900);
    await step('sealed again', () => s.find('直接打开'));
    await s.press(80, 300);
    await slide(s, [80, 300], [220, 300]);
    await step('torn');
    await slide(s, [220, 300], [330, 300]);
    await step('off');
    await s.release();
    await goThrough(s, step);
  },
  斩开: async (s, step) => {
    await s.press(90, 580);
    await slide(s, [90, 580], [300, 360], 3);
    await step('cut');
    await s.release();
    await goThrough(s, step);
  },
  蓄爆: async (s, step) => {
    // Let go early, it calms down. A picture takes long enough to charge it, so none is taken of this.
    await s.press(196, 460);
    await s.release();
    await sleep(900);
    await step('calm', () => s.find('直接打开'));
    await s.press(196, 460);
    await step('charging');
    await s.find('下一张', { withinMs: 9000 });
    await s.release();
    await goThrough(s, step);
  },
  烧开: async (s, step) => {
    await s.tapAt(240, 400);
    await sleep(800);
    await step('burning');
    await goThrough(s, step);
  },
  剥开: async (s, step) => {
    await s.press(310, 300);
    await slide(s, [310, 300], [190, 420]);
    await step('peeled');
    await s.release();
    await goThrough(s, step);
  },
};

await trySections('packs_smoke', ways, { baseUrl, outDir, screen: 'packs', only, frameMs: 120, query: '&gpu=webgl2' });
