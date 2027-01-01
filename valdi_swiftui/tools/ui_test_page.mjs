// The browser's side of the XCUITest module (Sources/XCUITest): opens a page with a SwiftUI app and does to it what a UI test asks.
//
//   node valdi_swiftui/tools/ui_test_page.mjs <baseUrl> [--locale zh-CN]
//
// Reads one command a line, as JSON, from its input, and answers each with a line: { value } or { error }.
import fs from 'node:fs';
import readline from 'node:readline';
import { CHROMIUM_ARGS, PHONE, Session, chromium, sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

const args = process.argv.slice(2);
const at = args.indexOf('--locale');
const locale = at >= 0 ? args.splice(at, 2)[1] : 'zh-CN';
const baseUrl = args[0];
if (!baseUrl) {
  console.error('usage: node ui_test_page.mjs <baseUrl> [--locale <locale>]');
  process.exit(2);
}

const browser = await chromium.launch({ args: CHROMIUM_ARGS });

// An app on a phone reaches every server on its network; a page only those that allow it. (The browser's own switch for
// this also takes the memory away that workers share.)
async function allowServers(page) {
  const here = new URL(baseUrl).origin;
  await page.route(url => url.protocol.startsWith('http') && url.origin !== here, async route => {
    try {
      const response = await route.fetch({ maxRedirects: 0 });
      await route.fulfill({ response, headers: { ...response.headers(), 'access-control-allow-origin': '*', 'access-control-expose-headers': '*' } });
    } catch {
      await route.abort('connectionfailed').catch(() => {});
    }
  });
}
async function prepare(page) {
  // Ten calls, as it is otherwise, do not say who began what crashed.
  await page.addInitScript(() => { Error.stackTraceLimit = 60; });
  watchForACrash(page);
  await page.addInitScript(values => { for (const [name, value] of Object.entries(values)) sessionStorage.setItem(name, value); }, ofTheWindow);
  await allowServers(page);
}
let session;
/** What the window has, which a device brings back with the app, and a browser with the tab. */
let ofTheWindow = {};
/** Fails once the app has crashed. Nothing it is asked for after that would ever be done. */
let crash;
function watchForACrash(page) {
  crash = new Promise((_, reject) => {
    page.on('console', message => {
      if (message.text().startsWith('Engine stopped')) reject(new Error(`The app crashed: ${message.text().split('\n', 60).join('\n')}`));
    });
    page.on('crash', () => reject(new Error('The app crashed, and its page with it')));
  });
  crash.catch(() => {});
}
/** The device: what the app keeps is there for its next launch, as the browser keeps it for the page. */
const device = await Session.context(browser, { ...PHONE, locale });
const page = () => {
  if (!session) throw new Error('The app is not running');
  return session;
};

/**
 * Waits until nothing moves any more, as Apple's tests do before each action. A page at rest asks for no more frames.
 * What never rests, such as a spinner, holds it up for a second in which nothing else changes its place: the places of
 * what rolls are only told at the end.
 */
async function rest() {
  const places = async () => JSON.stringify((await page().tree()).map(({ node, x, y, w, h }) => [node, x, y, w, h]));
  const isAtRest = () => page().page.evaluate(async () => {
    // What was just done shows with the next frame.
    for (let i = 0; i < 3; i++) await new Promise(requestAnimationFrame);
    return window.__smokeEngine._neovaldi_next_step_delay() !== 0;
  });
  const until = Date.now() + 8000;
  let before, since;
  while (!(await isAtRest()) && Date.now() < until) {
    const now = await places();
    if (now !== before) [before, since] = [now, Date.now()];
    else if (Date.now() - since > 1000) return;
  }
}

const frames = count => page().page.evaluate(async count => {
  for (let i = 0; i < count; i++) await new Promise(requestAnimationFrame);
}, count);

const commands = {
  /** `files` are paths on this computer, which the app finds under the same paths. */
  async launch({ options, files }) {
    await commands.terminate();
    const contents = Object.fromEntries(files.map(path => [path, fs.readFileSync(path).toString('base64')]));
    session = await Session.open(browser, baseUrl, { ...PHONE, locale }, { context: device, appLaunch: { options, contents }, settles: false, prepare, drawsOnlyWhenAsked: true });
  },
  /** At once, whatever it is doing: the page is told that it is left, and nothing more. */
  async terminate() {
    ofTheWindow = (await session?.page.evaluate(() => ({ ...sessionStorage })).catch(() => undefined)) ?? ofTheWindow;
    await session?.close();
    session = undefined;
  },
  tree: async () => (await page().tree()).map(({ node, container, role, id, name, value, givenValue, selected, disabled, hittable, x, y, w, h }) =>
    ({ node, container, role, id, name, value: role === 'textbox' ? value : givenValue, selected, disabled, hittable, x, y, w, h })),
  size: async () => ({ w: page().viewport.width, h: page().viewport.height }),
  rest,
  async press({ x, y, seconds }) {
    // Both ends of a tap are sent at once: a busy computer may take so long to answer the first that it would be a long press.
    if (seconds === 0) return page().tapAt(x, y);
    await page().press(x, y);
    // The engine takes no frame for more than a tenth of a second of a hold, however slow it was.
    await Promise.all([sleep(seconds * 1000), frames(seconds * 10)]);
    await page().release();
  },
  async drag({ x, y, toX, toY, seconds }) {
    await page().press(x, y);
    await sleep(seconds * 1000);
    // Two moves at the least: the first says that it is a drag.
    for (let i = 1; i <= 8; i++) {
      await page().moveTo(x + ((toX - x) * i) / 8, y + ((toY - y) * i) / 8);
      await sleep(30);
    }
    await page().release();
  },
  wheel: ({ x, y, by, sideways }) => page().wheel(x, y, by, sideways),
  async type({ text }) {
    const keyboard = page().page.keyboard;
    for (const part of text.split(/([\u{8}\n])/u).filter(Boolean)) {
      if (part === '\u{8}') await keyboard.press('Backspace');
      else if (part === '\n') await keyboard.press('Enter');
      else await keyboard.insertText(part);
    }
  },
  isEditing: () => page().page.evaluate(() => ['text-input', 'text-area'].includes(document.activeElement?.id)),
  show: ({ isShown }) => page().page.evaluate(isShown => {
    Object.defineProperty(document, 'hidden', { configurable: true, get: () => !isShown });
    document.dispatchEvent(new Event('visibilitychange'));
  }, isShown),
  async screenshot() {
    await page().draw();
    return (await page().page.screenshot()).toString('base64');
  },
  /** What the page logged, and what of it is a failure. */
  logs: async () => ({ all: page().logs.map(entry => `${entry.type}: ${entry.text}`), bad: page().badLogs() }),
};

/** What does not need the app to go on. */
const OF_THE_RUNNER = new Set(['launch', 'terminate', 'logs']);
for await (const line of readline.createInterface({ input: process.stdin })) {
  const { do: name, ...given } = JSON.parse(line);
  let answer;
  try {
    const done = Promise.resolve(commands[name](given));
    // It may still fail after the crash that it did not live to see.
    done.catch(() => {});
    answer = { value: (await (OF_THE_RUNNER.has(name) ? done : Promise.race([crash, done]))) ?? null };
  } catch (error) {
    answer = { error: String(error.message ?? error) };
  }
  process.stdout.write(`${JSON.stringify(answer)}\n`);
}
await browser.close();
