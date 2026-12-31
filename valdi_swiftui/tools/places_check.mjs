// Goes from one thing to another without seeing them, in a browser: by rotors, by what belongs
// together, by actions that stand for gestures. It looks at what a screen reader is given and
// does what one does. The page is the demo's `--gallery places`.
//
//   node valdi_swiftui/tools/places_check.mjs <baseUrl> [folder for pictures]
import { sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';
import { Checks } from './gallery_checks.mjs';

const checks = new Checks('places_check.mjs', 'places', 2);
const { step, shows, shot } = checks;
await checks.open();
const { session } = checks;
const { page } = session;
const mirror = (name) => page.locator(`#accessibility > [aria-label="${name}"]`);
const text = (words) => page.locator('#accessibility > *').filter({ hasText: words }).and(page.locator(':not([data-action]):not([data-goto]):not([role=navigation]):not([role=group])')).first();
// A click that no pointer made, as a screen reader's.
const click = (locator) => locator.first().evaluate((el) => el.click());
const button = (name) => page.locator('#accessibility button[data-action], #accessibility button[data-goto]').filter({ hasText: name });
const equal = (is, wanted) => { if (is !== wanted) throw new Error(`${JSON.stringify(is)}, not ${JSON.stringify(wanted)}`); };
const until = (test, what) => session.waitFor(test, 15000, 100, what);
const said = (politeness) => page.locator(`.announcer[aria-live=${politeness}]`).textContent();
const focusedText = () => page.evaluate(() => document.activeElement.getAttribute('aria-label') ?? document.activeElement.textContent);

await step('how things are is read out at the start', async () => { await until(async () => (await said('polite')) === 'did nothing', 'the summary'); await shot('places'); });
await step('a field looks for something', async () => equal(await mirror('Find').getAttribute('role'), 'searchbox'));
await step('a rotor is a list of places to go to', async () => {
  const rotor = page.locator('#accessibility > [role=navigation][aria-label="With a map"]');
  equal((await rotor.locator('button').allTextContents()).join(), 'Stop 2,Stop 14,Stop 26');
  await click(rotor.locator('button').nth(2));
  await until(async () => (await focusedText()).includes('Stop 26'), 'the reader to come to the stop');
  await shot('places rotor');
  await click(rotor.locator('button').nth(0));
  await until(async () => /Stop 2$/.test(await focusedText()), 'the reader to come back');
});
await step('a rotor selects words', async () => {
  await click(button('island'));
  await until(() => page.evaluate(() => getSelection().toString() === 'island'), 'the word to be selected');
});
await step('a label names what it belongs to, and one goes on to the next of a group', async () => {
  const content = page.locator('#accessibility > [aria-labelledby]');
  equal(await content.evaluate((el) => el.getAttribute('aria-labelledby').split(' ').map((id) => document.getElementById(id).textContent).join()), 'Platform,4');
  equal(await text('Ticket').evaluate((el) => document.getElementById(el.getAttribute('aria-flowto')).textContent), '2.40 €');
  await click(button('Go to 2.40 €'));
  await until(async () => (await focusedText()) === '2.40 €', 'the reader to go on');
});
await step('words are spelled out, and code is code', async () => {
  const part = text('Code X7-B').locator('span');
  equal(await part.textContent(), 'X7-B');
  equal(await part.getAttribute('data-ssml'), '{"say-as":{"interpret-as":"characters"}}');
  equal(await part.getAttribute('data-speak-as'), 'spell-out');
  equal(await text('let fare').getAttribute('role'), 'code');
  equal(await text('let fare').getAttribute('translate'), 'no');
});
await step('gestures are actions and keys', async () => {
  await click(button('Zoom In'));
  await shows('did zoomed 125');
  await mirror('Map').focus();
  await sleep(300);
  await page.keyboard.press('+');
  await shows('did zoomed 156');
  await page.keyboard.press('PageDown');
  await shows('did page 2');
  await until(async () => (await said('polite')) === 'Page 2 of 5', 'the page to be read out');
  await click(button('Scroll Up'));
  await shows('did page 1');
});
await step('who presses a button again and again stays at it, while what it does changes what is said', async () => {
  await button('Scroll Down').first().focus();
  for (const number of [2, 3]) {
    await page.keyboard.press('Enter');
    await shows(`did page ${number}`);
    await until(async () => (await said('polite')) === `Page ${number} of 5`, 'the page to be read out');
    equal(await focusedText(), 'Scroll Down');
  }
});
await step('a screen reader is told of the shape of a view', async () => {
  const { width, height } = await mirror('Pad').evaluate((el) => el.getBoundingClientRect());
  equal(`${width} ${height}`, '40 40');
});
await step('fingers go through to a view once it was pressed', async () => {
  equal(await mirror('Pad').getAttribute('role'), 'button');
  await mirror('Pad').focus();
  await click(mirror('Pad'));
  equal(await mirror('Pad').getAttribute('role'), 'application');
  await mirror('Map').focus();
  equal(await mirror('Pad').getAttribute('role'), 'button');
});
await step('a thing is carried by name', async () => {
  await click(button('Drag'));
  await until(async () => (await said('assertive')).startsWith('Dragging'), 'to be told of it');
  equal((await button('half').allTextContents()).join(), 'Left half,Right half');
  await shot('places dragging');
  await click(button('Cancel Drag'));
  await until(async () => (await button('half').count()) === 0, 'the drag to be called off');
  await click(button('Drag'));
  await until(async () => (await button('half').count()) === 2, 'the places to let go');
  await click(button('Right half'));
  await shows('Packed');
});
await step('a finger carries it as well', async () => {
  await session.tap('Unpack');
  const [coat, suitcase] = [await session.find('Coat'), await session.find('Suitcase')];
  await session.press(coat.x + coat.w / 2, coat.y + coat.h / 2);
  await sleep(2000);
  await session.moveTo(coat.x + coat.w, coat.y + coat.h / 2);
  await sleep(500);
  await session.moveTo(suitcase.x + suitcase.w / 2, suitcase.y + suitcase.h / 2);
  await sleep(500);
  await shot('places carried');
  await session.release();
  await shows('Packed');
});
await step('actions of a category are a group', async () => {
  const group = page.locator('#accessibility > [role=group][aria-label="Edit"]');
  equal((await group.locator('button').allTextContents()).join(), 'Rename,Copy');
  await click(group.locator('button').nth(1));
  await shows('did copied');
  await click(button('Open'));
  await shows('did opened');
});
await step('a long touch shows a small control large', async () => {
  for (const [name, picture, does] of [['Tickets', 'large label', 'did tickets'], ['Favorite', 'large view', 'did saved']]) {
    const { x, y, w, h } = await session.find(name);
    await session.press(x + w / 2, y + h / 2);
    await sleep(2500);
    await shot(`places ${picture}`);
    await session.release();
    await shows(does);
  }
});
await checks.end();
