// Uses an app without a finger, in a browser: as a screen reader does, by the page's real elements,
// and by the keys. The page is the demo's `--gallery assisted`.
//
//   node valdi_swiftui/tools/assisted_check.mjs <baseUrl>
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
import { PHONE, Session, launchBrowser, sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

if (!process.argv[2]) {
  console.error('usage: node assisted_check.mjs <baseUrl>');
  process.exit(2);
}
const browser = await launchBrowser();
const session = await Session.open(browser, process.argv[2], { ...PHONE, locale: 'en-US' }, { appLaunch: { options: ['--gallery', 'assisted'], contents: {} } });
const { page } = session;
const mirror = (name) => page.locator(`#accessibility > [aria-label="${name}"]`);
// A click that no pointer made, as a screen reader's; one from a script would not be trusted.
const click = (locator) => locator.evaluate((el) => el.click());
const shows = (text) => session.waitFor(async () => (await session.tree()).some((node) => node.name.includes(text)), 8000, 100, `"${text}" to show`);
let failed = 0;
async function step(name, run) {
  try {
    await run();
    const bad = session.badLogs();
    if (bad.length > 0) throw new Error(`the page logged: ${bad[0]}`);
    console.log(`ok    ${name}`);
  } catch (error) {
    failed += 1;
    console.log(`FAIL  ${name}: ${String(error.message).slice(0, 600)}`);
    if (failed === 1) console.log(await page.locator('#accessibility').innerHTML());
  }
}
const equal = (is, wanted) => { if (is !== wanted) throw new Error(`${JSON.stringify(is)}, not ${JSON.stringify(wanted)}`); };

await step('a heading has its level', async () => equal(await page.locator('#accessibility [role=heading]').first().getAttribute('aria-level'), '1'));
await step('a view is pressed by its name', async () => { await click(mirror('A mail')); await shows('did opened'); });
await step('named actions are buttons after it', async () => {
  const actions = page.locator('#accessibility > [data-action]');
  equal((await actions.allTextContents()).join(), 'Archive,Flag');
  await click(actions.nth(1));
  await shows('did flagged');
});
await step('what else is known of it is said', async () => {
  const mail = mirror('A mail');
  equal(await mail.getAttribute('aria-description'), 'From: Ann');
  equal(await mail.getAttribute('title'), 'Letter，Message');
  equal(await page.locator(`#${await mail.getAttribute('aria-details')}`).textContent(), 'Size: 2 KB');
});
await step('the values of a chart are a table', async () => {
  const id = await mirror('Walks').getAttribute('aria-details');
  const table = page.locator(`#${id}`);
  equal(await table.locator('caption').textContent(), 'Walks: Most on Tuesday');
  equal((await table.locator('tr').allInnerTexts()).map((row) => row.split(/\s*\t\s*/).join('|')).join(), 'Day|Way (0 km – 10 km),Ann,Mon|3 km,Tue|7 km,Wed|5 km');
});
await step('the arrows step a value', async () => {
  await mirror('Rating').focus();
  await sleep(300);
  await page.keyboard.press('ArrowUp');
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('ArrowDown');
  await session.waitFor(async () => (await mirror('Rating').getAttribute('aria-valuetext')) === '4 of 5', 8000, 100, 'the rating to rise');
  await mirror('Level').focus();
  await sleep(300);
  await page.keyboard.press('ArrowLeft');
  await session.waitFor(async () => (await mirror('Level').getAttribute('aria-valuenow')) === '40', 8000, 100, 'the level to fall');
});
await step('another view is used in place of one', async () => {
  equal(await mirror('Knob').getAttribute('role'), 'checkbox');
  await click(mirror('Knob'));
  await session.waitFor(async () => (await mirror('Knob').getAttribute('aria-checked')) === 'true', 8000, 100, 'the knob to turn');
});
await step('the app sends the keys to a view that hears them', async () => {
  await session.tap('To board');
  await shows('board true');
  equal(await mirror('Board').getAttribute('role'), 'application');
  equal(await mirror('Board').evaluate((el) => el === document.activeElement), true);
  for (const key of ['ArrowRight', 'ArrowRight', 'ArrowLeft']) await page.keyboard.press(key);
  await shows('at 1');
  await page.keyboard.press('Tab');
  await shows('board false');
});
await step('the app takes the focus from a view', async () => {
  await mirror('Board').focus();
  await shows('board true');
  await page.keyboard.press('q');
  await shows('board false');
  await session.waitFor(() => page.evaluate(() => document.activeElement === document.body), 8000, 100, 'nothing to have the focus');
  await page.keyboard.press('ArrowRight');
  await sleep(300);
  await shows('board false');
  await shows('at 1');
});
await step('Tab stops at a view with controls in it, and at each of them', async () => {
  await mirror('Pair').focus();
  await sleep(300);
  await page.keyboard.press('p');
  await shows('did paired');
  await page.keyboard.press('Tab');
  await page.keyboard.press('Tab');
  await shows('two true');
  equal(await page.evaluate(() => document.activeElement.getAttribute('aria-label')), 'Two');
  await page.keyboard.press('Enter');
  await shows('did two');
  await page.keyboard.press('Shift+Tab');
  await page.keyboard.press('Shift+Tab');
  await session.waitFor(() => page.evaluate(() => document.activeElement.getAttribute('aria-label') === 'Pair'), 8000, 100, 'the view around them to have the focus');
});
await step('a control is pressed where the view around it says', async () => {
  await click(mirror('Aim'));
  await shows('did aimed');
});
await step('the app sends a screen reader to a text', async () => {
  await session.tap('To result');
  await shows('result true');
  await session.waitFor(() => page.evaluate(() => document.activeElement.textContent.startsWith('did ')), 8000, 100, 'the text to have the focus');
  await mirror('Save').focus();
  await shows('result false');
});
await step('shortcuts press controls and commands', async () => {
  equal(await mirror('Save').getAttribute('aria-keyshortcuts'), 'Control+S');
  await session.tap('Name');
  await sleep(500);
  await page.keyboard.type('ab');
  await page.keyboard.press('Control+s');
  await shows('did saved');
  equal(await mirror('Aim').getAttribute('aria-keyshortcuts'), 'Shift+Control+A');
  await page.keyboard.press('Control+Shift+A');
  await shows('did aimed');
  await page.keyboard.press('Control+k');
  await session.waitFor(async () => session.logs.some((entry) => entry.text === 'commanded'), 8000, 100, 'the command');
  await page.keyboard.press('Escape');
  await shows('did left ab');
});
await step('a pointer is followed over a view', async () => {
  const board = await session.find('Board');
  // The browser says where a mouse is in whole points, and the view may begin between two.
  const isAt = (x, y) => session.waitFor(async () => {
    const at = /pointer (\d+),(\d+)/.exec((await session.tree()).map((node) => node.name).join(' '));
    return at !== null && Math.abs(at[1] - x) <= 1 && Math.abs(at[2] - y) <= 1;
  }, 8000, 100, `the pointer to be at ${x}, ${y}`);
  await page.mouse.move(board.x + 10, board.y + 5);
  await isAt(10, 5);
  await page.mouse.move(board.x + 30, board.y + 20);
  await isAt(30, 20);
  await page.mouse.move(board.x + 30, board.y + 300);
  await shows('pointer away');
});
await step('an assistive technology is noticed', async () => {
  await shows('read false signs false');
  await sleep(1100);
  // Trusted, as nothing else in the page can make one: the pointer goes to the elements for once.
  await page.addStyleTag({ content: '#accessibility > * { pointer-events: auto !important; } #accessibility { z-index: 1000; }' });
  await mirror('Save').click({ force: true });
  await shows('read true');
});
await step('a screen without colors is told of', async () => {
  await page.emulateMedia({ forcedColors: 'active' });
  await shows('signs true');
});
await browser.close();
console.log(failed === 0 ? 'All steps passed.' : `${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
