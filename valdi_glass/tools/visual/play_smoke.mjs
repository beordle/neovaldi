// node tools/visual/play_smoke.mjs <baseUrl> <outDir> [play...]
//
// Tries the plays of `?screen=play`, each in a page of its own, with a finger: does what the hint
// under the header says and checks what the accessibility mirror then holds. A picture is left in
// <outDir> at every step. Names of plays after <outDir> run those alone. Exits with 1 if any fails.
import { PHONE, sleep, trySections } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/play_smoke.mjs <baseUrl> <outDir> [play...]');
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
  贴边: async (s, step) => {
    const ball = async () => centre(await s.find('悬浮球'));
    const from = await ball();
    // The middle of a ball at rest is on screen, though half of it has sunk in.
    from[0] = Math.min(from[0], PHONE.width - 10);
    await step('at-rest');
    await s.press(...from);
    await slide(s, from, [from[0] - 80, from[1] - 40]);
    await step('neck');
    await slide(s, [from[0] - 80, from[1] - 40], [110, from[1] - 60]);
    await step('free');
    await s.release();
    await step('other-side', () => s.waitFor(async () => (await ball())[0] < 40, 8000, 200, 'the ball to sink into the left edge'));
    await s.tapAt(18, (await ball())[1]);
    await step('open', () => s.find('听一段'));
    await sleep(900);
    await step('opened');
    await s.tap('听一段');
    await step('told', () => s.find('好，听一段'));
  },
  绽放: async (s, step) => {
    const at = [200, 560];
    await s.press(...at);
    await sleep(1500);
    await step('open');
    await slide(s, at, [at[0] + 66, at[1] - 22]);
    await sleep(700);
    await step('toward');
    await s.release();
    await step('told', () => s.waitFor(() => s.has('追问'), 5000, 100, 'the choice to be told'));
  },
  看穿: async (s, step) => {
    await step('two');
    const lens = centre(await s.find('译文镜片'));
    await s.press(...lens);
    await slide(s, lens, [lens[0] + 60, lens[1] + 120]);
    await step('moved');
    await slide(s, [lens[0] + 60, lens[1] + 120], [lens[0] + 110, lens[1] + 190]);
    await step('fused');
    await s.release();
  },
  下拉: async (s, step) => {
    const at = [196, 420];
    await s.press(...at);
    await slide(s, at, [at[0], at[1] + 95]);
    await step('neck', () => s.waitFor(async () => !(await s.has('松手就去拿')), 1000, 200, 'the neck to hold'));
    await s.release();
    await sleep(900);
    await step('not-counted', () => s.find('今天'));
    await s.press(...at);
    await slide(s, at, [at[0], at[1] + 230]);
    await step('loose', () => s.find('松手就去拿'));
    await s.release();
    await step('fetching', () => s.find('去拿了…'));
    await step('fetched', () => s.find('拿回来 1 次', { withinMs: 9000 }));
  },
  小岛: async (s, step) => {
    await step('one', () => s.find('岛'));
    await s.tap('开始海边的雨');
    await sleep(900);
    await step('two', () => s.find('换到写周报'));
    await s.tap('开始煮面');
    await sleep(900);
    await step('three', () => s.find('换到海边的雨'));
    await s.tap('岛');
    await sleep(900);
    await step('open');
    await s.tap('换到写周报');
    await step('forward', () => s.find('换到煮面'));
    await s.tap('结束煮面');
    await s.tap('结束海边的雨');
    await s.tap('结束写周报');
    await sleep(900);
    await step('idle');
  },
  分合: async (s, step) => {
    await step('one');
    const from = centre(await s.find('扯开'));
    await s.press(...from);
    await slide(s, from, [from[0], from[1] + 110]);
    await step('stretched');
    await slide(s, [from[0], from[1] + 110], [from[0], from[1] + 200]);
    await s.release();
    await step('apart', () => s.find('推回去'));
    await sleep(900);
    await step('rest');
    const back = centre(await s.find('推回去'));
    await s.drag(...back, back[0], back[1] - 190, { steps: 6 });
    await sleep(900);
    await step('joined', () => s.find('扯开'));
  },
};

await trySections('play_smoke', plays, { baseUrl, outDir, screen: 'play', only });
