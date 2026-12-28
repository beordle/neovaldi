// node tools/visual/wall_smoke.mjs <baseUrl> <outDir> [play...]
//
// Tries the plays of `?screen=wall`, `?screen=sites`, `?screen=cards`, `?screen=stickers`,
// `?screen=treasures` and `?screen=materials`, and the way from one screen to another,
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
  焦点墙: async (s, step) => {
    await step('wall');
    await s.press(196, 520);
    await slide(s, [196, 520], [130, 470]);
    await step('between');
    await s.release();
    await step('rests');
    await s.press(196, 520);
    await s.release();
    await step('taken', () => s.find(/点一下放回墙上/));
    await s.tap(/点一下放回墙上/);
    await step('back');
  },
  流动墙: async (s, step) => {
    await step('drifts');
    await s.press(196, 520);
    await s.release();
    await step('taken', () => s.find(/点一下放回墙上/));
  },
  流体壳: async (s, step) => {
    await step('still');
    await s.press(196, 520);
    await slide(s, [196, 520], [330, 340]);
    await step('flowed');
    await s.release();
    await s.press(330, 340);
    await s.release();
    await step('taken', () => s.find(/点一下放回墙上/));
  },
  封面流: async (s, step) => {
    await step('first');
    await drag(s, [300, 520], [80, 520]);
    await step('turned');
    await s.press(196, 520);
    await s.release();
    await step('taken', () => s.find(/点一下放回墙上/));
    await s.tap(/点一下放回墙上/);
    await step('back');
  },
};

const cards = {
  拆包: async (s, step) => {
    const [x, top] = centre(await s.find('撕开卡包'));
    await step('sealed');
    await s.press(x - 130, top - 60);
    await slide(s, [x - 130, top - 60], [x - 30, top - 60]);
    await step('tearing');
    await slide(s, [x - 30, top - 60], [x + 120, top - 60]);
    await s.release();
    await step('open', () => s.find('翻开'));
    await s.tap('翻开');
    await step('turned', () => s.find(/，收下$/));
    for (let i = 0; i < 4; i++) {
      await s.tap(/，收下$/);
      await s.tap('翻开');
    }
    await s.tap(/，收下$/);
    await step('all', () => s.find('再拆一包'));
    await s.tap(/，云光$/);
    await step('taken', () => s.find(/点一下放回去/));
    await s.tap(/点一下放回去/);
    await s.tap('再拆一包');
    await step('another', () => s.find('撕开卡包'));
  },
  箔面: async (s, step) => {
    const at = centre(await s.find('盛放，云光'));
    await step('still');
    await s.press(...at);
    await slide(s, at, [at[0] + 110, at[1] - 90]);
    await step('leaning');
    await s.release();
    await s.tap('油膜');
    await step('film', () => s.find('琥珀，油膜'));
  },
  手牌: async (s, step) => {
    const at = centre(await s.find('一手牌'));
    await step('hand');
    await s.press(...at);
    await slide(s, at, [at[0] + 80, at[1]]);
    await step('picked');
    await slide(s, [at[0] + 80, at[1]], [at[0] + 80, at[1] - 140]);
    await s.release();
    await step('drawn', () => s.find(/点一下放回去/));
  },
  卡册: async (s, step) => {
    const at = centre(await s.find('暗涌，唱纹'));
    await step('album');
    await s.press(...at);
    await slide(s, at, [at[0] + 60, at[1] - 60]);
    await step('leaning');
    await s.release();
    await s.tap('暗涌，唱纹');
    await step('taken', () => s.find(/点一下放回去/));
    await s.tap(/点一下放回去/);
    await step('back', () => s.find('暗涌，唱纹'));
  },
};

const stickers = {
  卡包墙: async (s, step) => {
    await step('table');
    await s.tap('Orbita，拿起来');
    await step('taken', () => s.find('看原图'));
    await s.tap('看原图');
    await step('flat', () => s.find('变成卡包'));
    await s.tap('变成卡包');
    await s.tap('拆开');
    await step('poured', () => s.find('收起来'));
    await s.tap('收起来');
    await step('back', () => s.find('Orbita，拿起来'));
  },
  摇一摇: async (s, step) => {
    const at = centre(await s.find('抖一张出来'));
    await step('sealed');
    await s.press(...at);
    for (let i = 0; i < 4; i++) {
      await slide(s, [at[0] + (i % 2 ? 50 : 0), at[1]], [at[0] + (i % 2 ? -50 : 50), at[1]], 3);
    }
    await s.release();
    await step('shaken', () => s.find('小花'));
  },
  拼贴: async (s, step) => {
    await step('sheet');
    const flower = centre(await s.find('小花，放进去'));
    // Its hollow is the first of the sheet.
    await drag(s, flower, [75, 213], 8);
    await step('dragged', () => s.find('小花'));
    // Those that are left close up after each, so a tap may miss one that is still on its way.
    for (let i = 0; i < 12 && (await s.tree()).some(node => /，放进去$/.test(node.name)); i++) {
      await s.tap(/，放进去$/);
      await sleep(700);
    }
    await step('full', () => s.find('再来一张'));
  },
  揭贴纸: async (s, step) => {
    const at = centre(await s.find('太阳'));
    await s.press(...at);
    await slide(s, at, [at[0] - 8, at[1] - 26], 4);
    await step('peeling');
    await slide(s, [at[0] - 8, at[1] - 26], [190, 380]);
    await step('carried');
    await s.release();
    await step('stuck', () => s.find('太阳，贴好了'));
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

const treasures = {
  藏品柜: async (s, step) => {
    await step('shelves');
    await s.tap('第一缕光，拿起来');
    await step('taken', () => s.find('放回柜子里'));
    await s.tap('放回柜子里');
    await step('back', () => s.find('第一缕光，拿起来'));
  },
  徽章: async (s, step) => {
    await step('front');
    await s.tap('第一缕光，翻面');
    await step('turned over');
    await s.tap('换一件');
    await step('another', () => s.find('一百天，翻面'));
    await s.tap('虹彩');
    await step('rare');
  },
};

const materials = {
  材质: async (s, step) => {
    await step('all');
    await s.tap('丝绒，细看');
    const card = centre(await s.find('丝绒卡片'));
    await s.press(card[0] - 90, card[1] - 40);
    await slide(s, [card[0] - 90, card[1] - 40], [card[0] + 90, card[1] + 20]);
    await step('stroked');
    await s.release();
    await s.tap('丝绒开关，开');
    await step('switched', () => s.find('丝绒开关，关'));
  },
  混搭: async (s, step) => {
    await s.tap('写首页文案，没做');
    await step('written', () => s.find('写首页文案，做完了'));
    await s.tap('喜欢');
    await step('liked', () => s.find('喜欢了'));
  },
};

const chosen = plays => only.filter(name => name in plays);
for (const [screen, plays] of Object.entries({ wall, sites, cards, stickers, treasures, materials, console: switching })) {
  if (only.length === 0 || chosen(plays).length > 0) {
    await trySections(`${screen}_smoke`, plays, { baseUrl, outDir: `${outDir}/${screen}`, frameMs: 120, screen, only: chosen(plays) });
  }
}
