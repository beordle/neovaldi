// node tools/visual/liquid_smoke.mjs <baseUrl> <outDir> [idea...]
//
// Tries the ideas of the liquid screen (`?screen=liquid`), each in a page of its own: does what
// the hint under the header says and checks what the accessibility mirror then holds. A picture
// is left in <outDir> at every step. Names of ideas after <outDir> run those alone. Exits with 1
// if any step fails.
import { launchBrowser, PHONE, Session, sleep } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/liquid_smoke.mjs <baseUrl> <outDir> [idea...]');
  process.exit(2);
}

const middle = [PHONE.width / 2, PHONE.height / 2];
const centre = node => [node.x + node.w / 2, node.y + node.h / 2];

const ideas = {
  吞并: async (s, step) => {
    await step('two-rows', () => s.find('进行'));
    await s.wheel(...middle, -120);
    await step('swallowed', () => s.waitFor(async () => !(await s.has('进行')), 8000, 300, 'the tab bar to go'));
    await s.wheel(...middle, -700);
    await step('bead', () => s.find('展开', { withinMs: 8000 }));
    await s.tap('展开');
    await step('out-again', () => s.find('进行', { withinMs: 8000 }));
    await s.tap('试一下');
    await sleep(900);
    await step('thinking', () => undefined);
    // The reader went along with what they sent; what comes while they read back is not seen.
    await s.wheel(...middle, -200);
    await step('unseen', () => s.find('看新回复', { withinMs: 15000 }));
  },
  滴落: async (s, step) => {
    await s.tap('攒一滴');
    await s.tap('攒一滴');
    await sleep(500);
    await step('saved', () => undefined);
    // The drop hangs for two seconds, less than a picture takes on the software renderer.
    await s.tap('慢放动画');
    await s.tap('试一下');
    await sleep(250);
    await step('neck', () => undefined);
    const drop = await s.find('刚发出的消息', { withinMs: 8000 });
    // It is named where it is going, and rises there slowly.
    await sleep(1500);
    await step('free', () => undefined);
    await s.drag(...centre(drop), drop.x + drop.w / 2, drop.y + drop.h / 2 + 70, { steps: 5, stepMs: 30 });
    await step('taken-back', () => s.find('发送', { withinMs: 8000 }));
    await s.tap('恢复原速');
    await s.tap('发送');
    await step('answered', () => s.waitFor(() => s.has('收到'), 20000, 300, 'the answer'));
  },
  喂它: async (s, step) => {
    const passages = async () => (await s.all(/^段落 /)).filter(node => node.y > 160 && node.y < 690);
    const [first] = await passages();
    const composer = await s.find('要说的话');
    const from = [first.x + 80, first.y + 14];
    await s.press(...from);
    for (let i = 1; i <= 5; i++) {
      await s.moveTo(from[0] + i * 8, from[1]);
      await sleep(40);
    }
    await step('condensed', () => undefined);
    for (let i = 1; i <= 8; i++) {
      await s.moveTo(from[0] + 40, from[1] + ((composer.y - 30 - from[1]) * i) / 8);
      await sleep(40);
    }
    await step('near', () => undefined);
    await s.release();
    await step('eaten', () => s.find(/^上下文 /, { withinMs: 8000 }));
    await s.tap((await passages())[1]);
    await step('two-eaten', () => s.waitFor(async () => (await s.all(/^上下文 /)).length === 2, 8000, 300, 'two bumps'));
    const bump = await s.find(/^上下文 /);
    await s.drag(...centre(bump), bump.x + bump.w / 2, bump.y - 160, { steps: 6, stepMs: 40 });
    await step('torn-off', () => s.waitFor(async () => (await s.all(/^上下文 /)).length === 1, 8000, 300, 'one bump'));
    await s.tap('试一下');
    await step('answered', () => s.waitFor(() => s.has('收到'), 10000, 300, 'the answer'));
  },
  分身: async (s, step) => {
    // The jobs run on while the pictures are taken.
    await s.tap('慢放动画');
    await s.tap('试一下');
    await sleep(300);
    await step('budding', () => undefined);
    await s.waitFor(async () => (await s.all(/^任务 /)).length === 3, 8000, 200, 'three jobs');
    await sleep(2500);
    await step('working', () => undefined);
    const [one, two] = await s.all(/^任务 (查资料|配图)$/);
    const target = await s.find('任务 写稿');
    await s.drag(...centre(two ?? one), ...centre(target), { steps: 5, stepMs: 30 });
    await step('joined', () => s.find(/^任务 .*＋/, { withinMs: 8000 }));
    await s.tap('恢复原速');
    await step('asking', () => s.find('同意发出', { withinMs: 20000 }));
    await s.tap('同意发出');
    await step('done', () => s.waitFor(() => s.has('几滴都流回来了'), 30000, 400, 'the report'));
  },
  连断: async (s, step) => {
    await s.tap('试一下');
    const drop = await s.find('进行中的任务', { withinMs: 8000 });
    await sleep(500);
    await step('joined', () => undefined);
    const [x, y] = centre(await s.find('进行中的任务'));
    await s.press(x, y);
    for (let i = 1; i <= 5; i++) {
      await s.moveTo(x - i * 6, y - i * 18);
      await sleep(40);
    }
    await step('stretched', () => undefined);
    for (let i = 1; i <= 5; i++) {
      await s.moveTo(x - 30 - i * 20, y - 90 - i * 30);
      await sleep(40);
    }
    await s.release();
    await step('torn', () => s.find('接着做', { withinMs: 8000 }));
    // It is named where it comes to rest, a moment before it is there.
    await sleep(1500);
    await s.tap('接着做');
    await step('rejoined', () => s.find('进行中的任务', { withinMs: 8000 }));
    await sleep(600);
    await s.drag(drop.x + 26, drop.y + 26, PHONE.width - 4, drop.y - 300, { steps: 8, stepMs: 30 });
    await sleep(500);
    await step('aside', () => s.find('进行中的任务', { withinMs: 8000 }));
    await step('done', () => s.waitFor(() => s.has('收到'), 40000, 500, 'the answer'));
  },
  牵着: async (s, step) => {
    await step('reading', () => s.find('不带上下文'));
    await s.wheel(...middle, -260);
    await sleep(900);
    await step('another', () => undefined);
    const passages = (await s.all(/^段落 /)).filter(node => node.y > 130 && node.y < 680);
    await s.tap(passages[passages.length - 1]);
    await sleep(700);
    await step('compared', () => undefined);
    await s.tap('不带上下文');
    await step('cut', () => s.find('重新指向正在读的段落', { withinMs: 8000 }));
    await s.tap('重新指向正在读的段落');
    await s.tap('试一下');
    await sleep(1300);
    await step('agent-reads', () => undefined);
    await step('answered', () => s.waitFor(() => s.has('收到'), 20000, 400, 'the answer'));
  },
};

const failures = [];
const browser = await launchBrowser();
async function run(name, index) {
  const session = await Session.open(browser, baseUrl, PHONE, { outDir, query: 'screen=liquid', frameMs: 34 });
  let count = 0;
  let last = 'opening';
  try {
    if (index > 0) {
      await session.tap(name);
      await sleep(700);
    }
    await ideas[name](session, async (what, check) => {
      last = what;
      await check();
      await session.shot(`${index + 1}-${++count}-${what}`);
      console.log('ok  ', name, what);
    });
  } catch (error) {
    failures.push(`${name}, ${last}: ${error.message}`);
    console.log('FAIL', name, last, error.message);
    await session.shot(`${index + 1}-FAILED-${last}`);
  }
  failures.push(...session.badLogs().map(line => `${name}: ${line}`));
  await session.close();
}
// One at a time: the software renderer takes every core there is.
for (const [index, name] of Object.keys(ideas).entries()) {
  if (only.length === 0 || only.includes(name)) {
    await run(name, index);
  }
}
await browser.close();
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('liquid_smoke: OK');
