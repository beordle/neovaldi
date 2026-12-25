// node tools/visual/light_smoke.mjs <baseUrl> <outDir> [play...]
//
// Tries the plays of `?screen=light`, each in a page of its own, with a finger: does what the hint
// under the header says and checks what the accessibility mirror then holds. A picture is left in
// <outDir> at every step. Names of plays after <outDir> run those alone. Exits with 1 if any fails.
import { PHONE, sleep, trySections } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/light_smoke.mjs <baseUrl> <outDir> [play...]');
  process.exit(2);
}

const centre = node => [node.x + node.w / 2, node.y + node.h / 2];

/** Moves a finger that is down to a point, in steps, and leaves it there. */
async function slide(s, [x0, y0], [x1, y1], steps = 6) {
  for (let i = 1; i <= steps; i++) {
    await s.moveTo(x0 + ((x1 - x0) * i) / steps, y0 + ((y1 - y0) * i) / steps);
    await sleep(60);
  }
}

const plays = {
  光纤: async (s, step) => {
    const drop = centre(await s.find('光纤另一头'));
    await sleep(1200);
    await step('lit');
    await s.press(...drop);
    await slide(s, drop, [drop[0] + 60, drop[1] + 90]);
    await sleep(500);
    await step('bent');
    await slide(s, [drop[0] + 60, drop[1] + 90], [60, 200], 8);
    await step('broken', () => s.find('断了，活儿传不过去'));
    await slide(s, [60, 200], drop, 8);
    await s.release();
    await step('mended', () => s.find('连着，活儿正从下面传上去'));
  },
  切割: async (s, step) => {
    await step('whole', () => s.find('一件活，三样事'));
    await s.press(140, 210);
    await slide(s, [140, 210], [140, 330], 5);
    await step('cutting');
    await slide(s, [140, 330], [140, 470], 4);
    await step('hot', () => s.find('切成 2 份，各走各的'));
    await s.release();
    await sleep(4500);
    await step('cold');
    await s.press(255, 470);
    await slide(s, [255, 470], [255, 210], 6);
    await s.release();
    await step('three', () => s.find('切成 3 份，各走各的'));
    await s.tap('合回去');
    await step('joined', () => s.find('一件活，三样事'));
  },
  分光: async (s, step) => {
    const drop = centre(await s.find('水滴'));
    await step('split', () => s.find('一束白光，拆成一道虹'));
    await s.press(...drop);
    await slide(s, drop, [drop[0], drop[1] + 45]);
    await step('grazing');
    await s.release();
    await s.tap('换成激光');
    await step('laser', () => s.find('激光只有一种颜色，拆不开'));
  },
  隔空: async (s, step) => {
    const upper = centre(await s.find('上面那块玻璃'));
    await step('far', () => s.find('各忙各的'));
    await s.press(...upper);
    await slide(s, upper, [upper[0], upper[1] + 86], 8);
    await step('near', () => s.find('没碰到，活儿已经交过去了'));
    await s.release();
    await step('stays', () => s.find('没碰到，活儿已经交过去了'));
  },
};

await trySections('light_smoke', plays, { baseUrl, outDir, screen: 'light', only, frameMs: 120 });
