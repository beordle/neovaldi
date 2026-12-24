// node tools/visual/console_smoke.mjs <baseUrl> <outDir>
//
// Works the console (`?screen=console`) as a person would: every tool, a whole run of the agent
// with what it asks, and the tab bar. A picture is left in <outDir> at every step. Exits with 1
// if any step fails.
import { launchBrowser, PHONE, Session, sleep } from './smoke_lib.mjs';

const [baseUrl, outDir] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/console_smoke.mjs <baseUrl> <outDir>');
  process.exit(2);
}

const middle = [PHONE.width / 2, PHONE.height / 2];
const browser = await launchBrowser();
const s = await Session.open(browser, baseUrl, PHONE, { outDir, query: 'screen=console', frameMs: 34 });
const failures = [];
let count = 0;
let last = 'opening';
async function step(what, check = () => undefined) {
  last = what;
  await check();
  await sleep(500);
  await s.shot(`${String(++count).padStart(2, '0')}-${what}`);
  console.log('ok  ', what);
}
const seen = (label, withinMs = 8000) => () => s.find(label, { withinMs });

try {
  await step('both-rows', seen('我'));
  await s.wheel(...middle, -160);
  await step('reading', seen('展开标签栏'));
  await s.tap('展开标签栏');
  await step('tabs-opened', seen('我'));

  await s.tap('工具');
  await step('tools', seen('权限'));
  for (const [surface, name] of [['磨砂', 'ground'], ['玻璃', 'glass'], ['实底', 'solid']]) {
    await s.tap(surface);
    await sleep(700);
    await step(`tools-${name}`, seen('权限'));
  }
  await s.tap('混搭');
  await sleep(300);
  await s.tap('权限');
  await step('access', seen('放手'));
  await s.tap('放手');
  await step('access-free');
  await s.tap('先问我');
  await sleep(400);
  await s.tap('收起工具');

  await s.tap('工具');
  await s.tap('力度');
  const slider = await s.find(/^力度 \d/, { withinMs: 8000 });
  await sleep(500);
  await s.press(slider.x + slider.w * 0.6, slider.y + slider.h / 2);
  await s.moveTo(slider.x + slider.w * 0.4, slider.y + slider.h / 2);
  await step('effort-held');
  await s.release();
  await step('effort', seen(/^力度 \d/));
  await s.tap('收起工具');

  await s.tap('工具');
  await s.tap('记忆');
  await step('context', seen(/^记忆 42%/));
  await s.tap(/^记忆 42%/);
  await step('squeezed', seen(/^记忆 18%/));
  await s.tap('收起工具');

  // The work is over in less time than a picture takes on the software renderer.
  await s.tap('慢放动画');
  await s.tap('试一下');
  await step('working', seen('停止'));
  await s.tap('恢复原速');
  await step('ask', seen('允许', 15000));
  await s.tap('磨砂');
  await sleep(700);
  await step('ask-ground', seen('允许'));
  await s.tap('混搭');
  await s.tap('允许');
  await s.find('删除滑块，拖到底才删除', { withinMs: 15000 });
  await step('danger');
  const track = await s.find('删除滑块，拖到底才删除');
  const y = track.y + track.h / 2;
  await s.drag(track.x + 20, y, track.x + track.w / 2, y, { steps: 5, stepMs: 30 });
  await step('danger-half-way', seen('删除滑块，拖到底才删除'));
  await s.drag(track.x + 20, y, track.x + track.w + 10, y, { steps: 8, stepMs: 30 });
  await step('changes', seen('收下', 15000));
  await s.tap('收下');
  await step('done', seen('工具'));

  await s.tap('工具');
  await s.tap('语音');
  await step('voice', seen('说完了'));
  await s.tap('说完了');
  await step('after-voice', seen('发送'));

  if (await s.has('展开标签栏')) {
    await s.tap('展开标签栏');
    await sleep(700);
  }
  await s.tap('进行');
  await step('another-tab', seen('回去派活'));
  await s.tap('回去派活');
  await step('back', seen('发送'));
  await s.tap('切换到浅色');
  await s.tap('工具');
  await step('light', seen('权限'));
  await s.tap('磨砂');
  await sleep(700);
  await step('light-ground', seen('权限'));
} catch (error) {
  failures.push(`${last}: ${error.message}`);
  console.log('FAIL', last, error.message);
  await s.shot(`FAILED-${last}`);
}
failures.push(...s.badLogs());
await s.close();
await browser.close();
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('console_smoke: OK');
