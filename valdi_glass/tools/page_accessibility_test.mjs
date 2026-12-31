// Where valdi_glass/web/page_accessibility.mjs takes who reads a page and goes on from it. In a browser, with a stand-in for the engine.
//   node --test valdi_glass/tools/page_accessibility_test.mjs
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before } from 'node:test';
import { launchBrowser } from './visual/smoke_lib.mjs';

const ORIGIN = 'http://page.test';
const TEXT = 2, BUTTON = 3, FOCUSABLE = 8;
let browser;
before(async () => { browser = await launchBrowser(); });
after(() => browser.close());

/** A book of `pages`, and a button after it. Its text can have the focus of the engine, or only that of the browser. */
async function openBook(t, pages, { isFocusable = false, turnsAfter = 0 } = {}) {
  const page = await browser.newPage();
  t.after(() => page.close());
  await page.route(`${ORIGIN}/**`, async (route) => {
    const { pathname } = new URL(route.request().url());
    if (pathname === '/') return route.fulfill({ contentType: 'text/html', body: '<div id="root"></div>' });
    return route.fulfill({ contentType: 'text/javascript', body: await readFile(new URL(`../web${pathname}`, import.meta.url)) });
  });
  await page.goto(ORIGIN);
  await page.evaluate(async ({ pages, flags, turnsAfter, roles }) => {
    const { createAccessibilityMirror } = await import('/page_accessibility.mjs');
    const book = window.book = { at: 0, turns: 0, revision: 1, detailsRevision: 1, focused: -1 };
    const details = { actions: ['Back', 'Next page'], turnsPage: 1 };
    const mod = {
      HEAPU8: null,
      _neovaldi_accessibility_json() {
        const node = (id, role, flags, y, label) => [id, role, flags, 0, y, 100, 20, label, '', '', '', 0];
        const words = JSON.stringify([node(1, roles.text, flags, 0, pages[book.at]), node(2, roles.button, roles.focusable, 40, 'after')]);
        mod.HEAPU8 = new TextEncoder().encode(`${words}\0`);
        return 0;
      },
      _neovaldi_accessibility_revision: () => book.revision,
      _neovaldi_focused_node: () => book.focused,
      _neovaldi_accessibility_focus(id) { if (id === 2 || flags !== 0) book.focused = id; },
      _neovaldi_set_accessibility_observed() {},
      nativeApp: {
        details: (id) => (id === 1 ? details : undefined),
        detailsRevision: () => book.detailsRevision,
        focus() {},
        noticeClick() {},
        focusedElement: () => 0,
        act() {
          book.turns += 1;
          // The app has something new to say, if only that it was asked.
          book.detailsRevision += 1;
          setTimeout(() => {
            if (book.at === pages.length - 1) return;
            book.at += 1;
            book.revision += 1;
          }, turnsAfter);
        },
      },
    };
    const mirror = createAccessibilityMirror({ mod, root: document.getElementById('root'), textInput: { owns: () => false } });
    const frame = () => { mirror.sync(); requestAnimationFrame(frame); };
    frame();
  }, { pages, flags: isFocusable ? FOCUSABLE : 0, turnsAfter, roles: { text: TEXT, button: BUTTON, focusable: FOCUSABLE } });
  await page.locator('[data-node="2"]').waitFor({ state: 'attached' });
  // What was asked for in a moment and the app's answer to it, and the frame that shows it.
  const rest = (ms = 50) => page.evaluate((ms) => new Promise((done) => setTimeout(() => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done, 20))), ms)), ms);
  return {
    rest,
    read: async () => { await page.evaluate(() => { const text = document.querySelector('[data-node="1"]'); if (!text.hasAttribute('tabindex')) text.tabIndex = -1; text.focus(); }); await rest(); },
    /** To the element after the one with the focus, as a screen reader goes that takes the focus along. */
    goOn: async () => {
      await page.evaluate(() => {
        const all = [...document.querySelectorAll('[data-node], button')];
        const next = all[all.indexOf(document.activeElement) + 1];
        if (!next.hasAttribute('tabindex')) next.tabIndex = -1;
        next.focus();
      });
      await rest();
    },
    press: async () => { await page.evaluate(() => { const next = document.querySelector('[data-action="1"]'); next.focus(); next.click(); }); await rest(); },
    place: () => page.evaluate(() => document.activeElement.textContent || document.activeElement.getAttribute('aria-label')),
    turns: () => page.evaluate(() => window.book.turns),
  };
}

for (const isFocusable of [false, true]) {
  const what = isFocusable ? 'a text with the focus of the engine' : 'a text';
  test(`going on from ${what} turns the page, and from the last one goes on`, async (t) => {
    const book = await openBook(t, ['one', 'two', 'three'], { isFocusable });
    await book.read();
    const places = [await book.place()];
    while (places.at(-1) !== 'after' && places.length < 8) {
      await book.goOn();
      places.push(await book.place());
    }
    // It is asked once whether there is a page after the last one, and "Back" is another action of the text.
    assert.deepEqual(places, ['one', 'two', 'three', 'Next page', 'Back', 'after']);
    assert.equal(await book.turns(), 3);
  });
}

test('pressing it does the same', async (t) => {
  const book = await openBook(t, ['one', 'two']);
  await book.press();
  assert.equal(await book.place(), 'two');
  await book.press();
  assert.equal(await book.place(), 'Next page');
});

test('a page that takes its time is gone back to, unless the user went on', async (t) => {
  const book = await openBook(t, ['one', 'two', 'three'], { turnsAfter: 400 });
  await book.read();
  await book.goOn();
  assert.equal(await book.place(), 'Next page');
  await book.rest(600);
  assert.equal(await book.place(), 'two');
  await book.goOn();
  await book.goOn();
  await book.rest(600);
  assert.equal(await book.place(), 'Back');
});
