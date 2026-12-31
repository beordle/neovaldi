// Keys for the engine's input model. The page only translates: which element has focus, where
// Tab goes next and what Enter does are the engine's (valdi_glass/host, EngineSession::key).
//
//   createKeyboardInput({ mod, textInput, mirrorRoot })
//     listens for keydown on the window. While a control of `textInput` (page_text_input.mjs)
//     has the browser's focus, typing is its own and only Tab, Escape and the vertical arrows
//     are passed on. The engine takes the arrows only when what is open acts on them (a list
//     that narrows as its field is typed in); otherwise they stay the field's, as the rest do.
//     `mirrorRoot` holds the accessibility mirror (page_accessibility.mjs): on one of its
//     buttons the browser itself turns Enter and Space into a click, which the mirror passes on
//     as an activation, so those two are left to it.

import { Notice } from './page_notice.mjs';

// The values of host::Key.
const KEYS = { Tab: 0, Enter: 1, ' ': 2, Escape: 3, ArrowLeft: 4, ArrowRight: 5, ArrowUp: 6, ArrowDown: 7, Home: 8, End: 9 };
const KEY_TEXT = 10;
const KEY_TAB = 0, KEY_ENTER = 1, KEY_SPACE = 2, KEY_ESCAPE = 3, KEY_UP = 6, KEY_DOWN = 7;
// The keys of a field being edited that the engine is asked about; the rest are the field's.
const FIELD_KEYS = [KEY_TAB, KEY_ESCAPE, KEY_UP, KEY_DOWN];
const MODIFIER_SHIFT = 1, MODIFIER_OTHER = 2;

export function createKeyboardInput({ mod, textInput, mirrorRoot }) {
  // Whether the focus is on the last of the app, or nowhere yet; with `isBack` on the first.
  const isAtEnd = (isBack) => {
    // The engine's focus: the browser's follows it with the next frame.
    const focused = mod._neovaldi_focused_node();
    if (focused < 0) return !isBack;
    const end = [...mirrorRoot.querySelectorAll('[data-node]')].filter((el) => el.tabIndex === 0).at(isBack ? 0 : -1);
    return end !== undefined && Number(end.getAttribute('data-node')) === focused;
  };
  window.addEventListener('keydown', (ev) => {
    // While the input method is composing, every key is the input method's.
    if (ev.isComposing || ev.keyCode === 229) return;
    // What the app acts on by itself has no other effect.
    if (mod.nativeApp?.key(ev)) {
      ev.preventDefault();
      return;
    }
    // A key named by one character types it; Object.hasOwn, since `ev.key` is the browser's text.
    const typed = [...ev.key].length === 1;
    const key = Object.hasOwn(KEYS, ev.key) ? KEYS[ev.key] : (typed ? KEY_TEXT : undefined);
    if (key === undefined) return;
    const inField = textInput.owns(ev.target);
    if (inField && !FIELD_KEYS.includes(key)) {
      textInput.moveCaretByLine(ev);
      return;
    }
    // What the page says stands between the app's last element and its first.
    if (key === KEY_TAB && Notice.has(ev.target)) ev.target.blur();
    else if (key === KEY_TAB && isAtEnd(ev.shiftKey)) {
      const own = Notice.first(ev.shiftKey);
      if (own) {
        ev.preventDefault();
        own.focus();
        return;
      }
    }
    if (ev.target instanceof HTMLButtonElement && mirrorRoot.contains(ev.target) && (key === KEY_ENTER || key === KEY_SPACE)) return;
    const modifiers = (ev.shiftKey ? MODIFIER_SHIFT : 0) |
      (ev.ctrlKey || ev.altKey || ev.metaKey ? MODIFIER_OTHER : 0);
    const press = () => mod._neovaldi_key_event(key, modifiers, key === KEY_TEXT ? ev.key.codePointAt(0) : 0);
    let taken = press();
    // Tab goes past what the app says does not answer to the user, unless there is nothing else.
    if (key === KEY_TAB) {
      const first = mod._neovaldi_focused_node();
      while (mod.nativeApp?.details(mod._neovaldi_focused_node())?.responds === false) {
        taken = press();
        if (mod._neovaldi_focused_node() === first) break;
      }
    }
    // What the engine acted on, the browser does not act on too: its own Tab order is the
    // mirror's, which is the engine's.
    if (taken) ev.preventDefault();
    else if (inField) textInput.moveCaretByLine(ev);
  });
  window.addEventListener('keyup', (ev) => {
    if (!ev.isComposing && mod.nativeApp?.key(ev)) ev.preventDefault();
  });
}
