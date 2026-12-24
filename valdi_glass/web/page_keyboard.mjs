// Keys for the engine's input model. The page only translates: which element has focus, where
// Tab goes next and what Enter does are the engine's (valdi_glass/host, EngineSession::key).
//
//   createKeyboardInput({ mod, inputEl, mirrorRoot })
//     listens for keydown on the window. `inputEl` is the <input> behind the engine's text
//     field: while it has the browser's focus, typing is its own and only Tab, Escape and the
//     vertical arrows are passed on. The engine takes the arrows only when what is open acts
//     on them (a list that narrows as its field is typed in); otherwise they stay the field's. `mirrorRoot` holds the accessibility mirror (page_accessibility.mjs): on one of
//     its buttons the browser itself turns Enter and Space into a click, which the mirror
//     passes on as an activation, so those two are left to it.

// The values of host::Key.
const KEYS = { Tab: 0, Enter: 1, ' ': 2, Escape: 3, ArrowLeft: 4, ArrowRight: 5, ArrowUp: 6, ArrowDown: 7, Home: 8, End: 9 };
const KEY_TEXT = 10;
const KEY_TAB = 0, KEY_ENTER = 1, KEY_SPACE = 2, KEY_ESCAPE = 3, KEY_UP = 6, KEY_DOWN = 7;
// The keys of a field being edited that the engine is asked about; the rest are the field's.
const FIELD_KEYS = [KEY_TAB, KEY_ESCAPE, KEY_UP, KEY_DOWN];
const MODIFIER_SHIFT = 1, MODIFIER_OTHER = 2;

export function createKeyboardInput({ mod, inputEl, mirrorRoot }) {
  window.addEventListener('keydown', (ev) => {
    // While the input method is composing, every key is the input method's.
    if (ev.isComposing || ev.keyCode === 229) return;
    // A key named by one character types it; Object.hasOwn, since `ev.key` is the browser's text.
    const typed = [...ev.key].length === 1;
    const key = Object.hasOwn(KEYS, ev.key) ? KEYS[ev.key] : (typed ? KEY_TEXT : undefined);
    if (key === undefined) return;
    if (ev.target === inputEl && !FIELD_KEYS.includes(key)) return;
    if (ev.target instanceof HTMLButtonElement && mirrorRoot.contains(ev.target) && (key === KEY_ENTER || key === KEY_SPACE)) return;
    const modifiers = (ev.shiftKey ? MODIFIER_SHIFT : 0) |
      (ev.ctrlKey || ev.altKey || ev.metaKey ? MODIFIER_OTHER : 0);
    // What the engine acted on, the browser does not act on too: its own Tab order is the
    // mirror's, which is the engine's.
    if (mod._neovaldi_key_event(key, modifiers, key === KEY_TEXT ? ev.key.codePointAt(0) : 0)) ev.preventDefault();
  });
}
