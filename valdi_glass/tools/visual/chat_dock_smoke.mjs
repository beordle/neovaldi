// node tools/visual/chat_dock_smoke.mjs <baseUrl> <outDir>
//
// Drives the chat dock screen (`?screen=chat-dock`): the dock merges when the conversation is
// moved toward older messages and stacks when it is moved back, the disc opens it by hand, the
// composer takes the whole row while it is edited and rises above a keyboard, and a message is
// sent. Each form is told by the frames of the controls in the accessibility mirror, and a
// picture of each is left in <outDir> to be looked at. Exits with 1 if any step fails.
import { launchBrowser, PHONE, Session, sleep } from './smoke_lib.mjs';

const [baseUrl, outDir] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/chat_dock_smoke.mjs <baseUrl> <outDir>');
  process.exit(2);
}

const failures = [];
const browser = await launchBrowser();
const session = await Session.open(browser, baseUrl, PHONE, { outDir, query: 'screen=chat-dock', settleName: '1-opened' });
const COMPOSER = '消息';
const middle = [PHONE.width / 2, PHONE.height / 2];

const forms = {
  // Two rows: the composer over the tabs, all three of which are there.
  stacked: async () => (await session.has('任务')) && (await session.find('对话')).y > (await session.find(COMPOSER)).y + 40,
  // One row: the chosen tab alone, level with the composer and before it.
  merged: async () => {
    const composer = await session.find(COMPOSER);
    const disc = await session.find('对话');
    return !(await session.has('任务')) && Math.abs(disc.y + disc.h / 2 - composer.y - composer.h / 2) < 3 && disc.x + disc.w < composer.x;
  },
  editing: async () => !(await session.has('对话')) && (await session.find(COMPOSER)).x < 80,
};

async function step(name, act, form) {
  try {
    await act();
    await session.waitFor(() => forms[form]().catch(() => false), 12000, 300, `the ${form} dock`);
    await session.settle(name);
    console.log('ok  ', name);
  } catch (error) {
    failures.push(`${name}: ${error.message}`);
    await session.page.screenshot({ path: `${outDir}/${name}-FAILED.png` });
    console.log('FAIL', name, error.message);
  }
}

await step('2-merged-by-scroll', () => session.wheel(...middle, -160), 'merged');
await step('3-stacked-by-scroll', () => session.wheel(...middle, 90), 'stacked');
await step('4-merged-again', () => session.wheel(...middle, -160), 'merged');
await step('5-opened-by-tap', () => session.tap('对话'), 'stacked');
await step('6-dark', () => session.tap('切换到深色'), 'stacked');
await step('7-editing', async () => {
  await session.tap('切换到浅色');
  await session.tap(COMPOSER);
}, 'editing');
await step('8-above-keyboard', async () => {
  await session.page.evaluate(() => window.__smokeEngine._neovaldi_set_keyboard_inset(300));
  await session.waitFor(async () => {
    const composer = await session.find(COMPOSER);
    return composer.y + composer.h <= PHONE.height - 300;
  }, 8000, 300, 'the composer above the keyboard');
}, 'editing');
await step('9-sent', async () => {
  await session.page.keyboard.type('hello');
  await sleep(500);
  await session.tap('发送');
  await session.page.evaluate(() => window.__smokeEngine._neovaldi_set_keyboard_inset(0));
  await session.waitFor(() => session.has('hello'), 8000, 300, 'the message');
  await session.waitFor(() => session.has('收到'), 8000, 300, 'the reply');
}, 'editing');

failures.push(...session.badLogs());
await browser.close();
if (failures.length > 0) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('chat_dock_smoke: OK');
