// Keys for the engine's input model. The page only translates: which element has focus, where
// Tab goes next and what Enter does are the engine's (valdi_glass/host, EngineSession::key).
//
//   createKeyboardInput({ mod, inputEl, mirrorRoot })
//     listens for keydown on the window. `inputEl` is the <input> behind the engine's text
//     field: while it has the browser's focus, typing is its own and only Tab and Escape are
//     passed on. `mirrorRoot` holds the accessibility mirror (page_accessibility.mjs): on one of
//     its buttons the browser itself turns Enter and Space into a click, which the mirror
//     passes on as an activation, so those two are left to it.

// The values of host::Key.
const KEYS = { Tab: 0, Enter: 1, ' ': 2, Escape: 3, ArrowLeft: 4, ArrowRight: 5, ArrowUp: 6, ArrowDown: 7, Home: 8, End: 9 };
const KEY_TAB = 0, KEY_ENTER = 1, KEY_SPACE = 2, KEY_ESCAPE = 3;
const MODIFIER_SHIFT = 1, MODIFIER_OTHER = 2;

export function createKeyboardInput({ mod, inputEl, mirrorRoot }) {
  window.addEventListener('keydown', (ev) => {
    // While the input method is composing, every key is the input method's.
    if (ev.isComposing || ev.keyCode === 229) return;
    const key = KEYS[ev.key];
    if (key === undefined) return;
    if (ev.target === inputEl && key !== KEY_TAB && key !== KEY_ESCAPE) return;
    if (ev.target instanceof HTMLButtonElement && mirrorRoot.contains(ev.target) && (key === KEY_ENTER || key === KEY_SPACE)) return;
    const modifiers = (ev.shiftKey ? MODIFIER_SHIFT : 0) |
      (ev.ctrlKey || ev.altKey || ev.metaKey ? MODIFIER_OTHER : 0);
    // What the engine acted on, the browser does not act on too: its own Tab order is the
    // mirror's, which is the engine's.
    if (mod._neovaldi_key_event(key, modifiers)) ev.preventDefault();
  });
}
