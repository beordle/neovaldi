// What a key event is to an app that hears the keys itself (page_native_app.mjs).
//
//   new KeyReader(hasCommandKey).read(event) -> { key, typed, modifiers, phase }
//     key        the key as the browser names it, `Space` for the space bar. What Option makes of a key is another character
//                on an Apple keyboard (ß for S), so there it is the key without it.
//     typed      the character that it types, empty for a key that types none
//     modifiers  what is held with it, and
//     phase      as `EventModifiers` and `KeyPress.Phases` (valdi_swiftui) count them

export const KEY_DOWN = 1, KEY_REPEAT = 2, KEY_UP = 4;
const CAPS_LOCK = 1, SHIFT = 2, CONTROL = 4, OPTION = 8, COMMAND = 16, NUMERIC_PAD = 32;
const NUMPAD = 3; // KeyboardEvent.DOM_KEY_LOCATION_NUMPAD

/** Whether the keyboard is one with a Command key. The app takes Control for it on others. */
export const hasCommandKey = /Mac|iPhone|iPad/.test(globalThis.navigator?.platform ?? '');

// The keys of a keyboard with the letters of English, for one of which nothing is known yet.
const ENGLISH = { Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';', Quote: "'", Backquote: '`', Comma: ',', Period: '.', Slash: '/' };
const inEnglish = (code) => ENGLISH[code] ?? /^(?:Key|Digit)(.)$/.exec(code)?.[1].toLowerCase();

export class KeyReader {
  #hasCommandKey;
  // What each key types by itself, by its place: as the browser says where it does, and as it was seen to.
  #plain = new Map();

  constructor(hasCommandKey) {
    this.#hasCommandKey = hasCommandKey;
    // Refused in a frame that may not know the keyboard.
    globalThis.navigator?.keyboard?.getLayoutMap?.().then((layout) => {
      for (const [code, key] of layout) if (!this.#plain.has(code)) this.#plain.set(code, key);
    }, () => {});
  }

  read(ev) {
    const isCharacter = [...ev.key].length === 1;
    // AltGr writes a character, and Windows says that Control and Alt are held with it.
    const writes = !this.#hasCommandKey && ev.getModifierState('AltGraph');
    const alt = ev.altKey && !writes, control = ev.ctrlKey && !writes;
    let key = ev.key === ' ' ? 'Space' : ev.key;
    if (this.#hasCommandKey && alt && (isCharacter || key === 'Dead')) key = (ev.code === 'Space' ? 'Space' : this.#plain.get(ev.code) ?? inEnglish(ev.code)) ?? key;
    else if (isCharacter && !alt && !control && !ev.shiftKey && !writes && ev.key !== ' ') this.#plain.set(ev.code, ev.key.toLowerCase());
    return {
      key,
      typed: isCharacter ? ev.key : '',
      modifiers: (ev.getModifierState('CapsLock') ? CAPS_LOCK : 0) | (ev.shiftKey ? SHIFT : 0) | (control ? CONTROL : 0) | (alt ? OPTION : 0) | (ev.metaKey ? COMMAND : 0) |
        (ev.location === NUMPAD ? NUMERIC_PAD : 0),
      phase: ev.type === 'keyup' ? KEY_UP : ev.repeat ? KEY_REPEAT : KEY_DOWN,
    };
  }
}
