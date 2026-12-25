// node tools/visual/wall_smoke.mjs <baseUrl> <outDir> [play...]
//
// Tries the plays of `?screen=wall` and `?screen=sites`, and the way from one screen to another,
// each in a page of its own, with a finger, and checks what the accessibility mirror then holds. A
// picture is left in <outDir> at every step. Names after <outDir> run those alone. Exits with 1 if any fails.
import { sleep, trySections } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/wall_smoke.mjs <baseUrl> <outDir> [play...]');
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
async function drag(s, from, to, steps) {
  await s.press(...from);
  await slide(s, from, to, steps);
  await s.release();
}

const wall = {
  唱片墙: async (s, step) => {
    await step('still');
    await s.press(196, 420);
    await slide(s, [196, 420], [230, 460], 4);
    await step('drawn');
    await s.release();
    await s.tap('唱片墙');
    await step('playing', () => s.find('放回去'));
    await s.tap('放回去');
    await step('back', () => s.find('唱片墙'));
  },
  照片流: async (s, step) => {
    await step('row');
    await s.press(300, 480);
    await slide(s, [300, 480], [230, 480]);
    await step('between');
    await slide(s, [230, 480], [170, 480], 4);
    await s.release();
    await step('next', () => s.find('山林 1'));
  },
  铁屑: async (s, step) => {
    await step('field');
    const first = centre(await s.find('第一块磁铁，N 极'));
    await drag(s, first, [first[0] + 60, first[1] + 120]);
    await step('moved');
    await s.tap('第一块磁铁，N 极');
    await step('turned', () => s.find('第一块磁铁，S 极'));
  },
  拼接: async (s, step) => {
    await step('apart', () => s.find('连上了 2 步'));
    const second = await s.find('出设计');
    const third = centre(await s.find('搭页面'));
    // The first ten points start the drag and do not move the block.
    await drag(s, third, [second.x + second.w / 2 - 14, second.y + second.h * 1.5 + 12], 10);
    await step('three', () => s.find('连上了 3 步'));
    await s.tap('搭页面');
    await step('thrown', () => s.find('连上了 2 步'));
  },
};

const sites = {
  斜墙: async (s, step) => {
    await step('wall');
    await drag(s, [200, 650], [200, 450]);
    await step('slid');
    await s.press(190, 420);
    await s.release();
    await step('open', () => s.find('放回墙上'));
  },
  环廊: async (s, step) => {
    await step('ring');
    await drag(s, [300, 480], [120, 480]);
    await step('turned');
  },
  时光: async (s, step) => {
    await step('now', () => s.find('正在用这版'));
    await drag(s, [300, 480], [195, 480]);
    await step('before', () => s.find('回到这一版'));
    await s.tap('回到这一版');
    await step('kept', () => s.find('正在用这版'));
  },
  手里: async (s, step) => {
    await step('held');
    await s.press(190, 480);
    await slide(s, [190, 480], [310, 440]);
    await step('turned');
    await s.release();
    await s.tap('山野面包，点一下换下一个');
    await step('next', () => s.find('小岛民宿，点一下换下一个'));
  },
};

// From one screen to the others, which starts on any.
const switching = {
  换页: async (s, step) => {
    await s.tap('切换页面');
    await step('list', () => s.find('展馆'));
    await s.tap('冰面');
    await step('ice', async () => {
      await s.find('切换页面');
      const place = await s.page.evaluate(() => new URLSearchParams(location.search).get('screen'));
      if (place !== 'ice') {
        throw new Error(`the address says ${place}`);
      }
    });
    await s.tap('切换页面');
    await s.tap('展馆');
    await step('gallery', () => s.find('切换页面'));
  },
};

const chosen = plays => only.filter(name => name in plays);
for (const [screen, plays] of Object.entries({ wall, sites, console: switching })) {
  if (only.length === 0 || chosen(plays).length > 0) {
    await trySections(`${screen}_smoke`, plays, { baseUrl, outDir: `${outDir}/${screen}`, frameMs: 120, screen, only: chosen(plays) });
  }
}
