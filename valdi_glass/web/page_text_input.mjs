// Text input. The engine draws the field, its caret and its selection; an <input> owns
// the keyboard, the input method and the system's edit menu, and is the one place the text
// and the selection are edited. It lies over the field, so the browser keeps the field
// above the keyboard, puts the candidate window next to it, and gives a long press on the
// field the paste menu. Every change is sent whole: text, selection, and the range the
// input method is still composing.
//
//   createTextInput({ mod, inputEl, viewport }) -> { place() }
//     installs `mod.textInput` (begin, select, setText, end), which the engine calls as a field
//     takes and loses focus, and listens on `inputEl`, the document's selection and the visual
//     viewport. place() moves `inputEl` over the field being edited; the frame loop calls it
//     after a step that changed the scene. `viewport.h` is what the keyboard's cover is measured
//     against.
import { allocCString } from './page_engine.mjs';

// A press on the field shorter than this is a tap; a longer one asks for the system's edit menu.
const LONG_PRESS_MS = 400;

export function createTextInput({ mod, inputEl, viewport }) {
  const fieldFramePtr = mod._malloc(16);
  let textInputActive = false;
  let composingStart = -1;
  let composingLength = 0;
  const sendTextInput = () => {
    if (!textInputActive) return;
    const text = inputEl.value;
    const ptr = allocCString(mod, text);
    const composing = composingStart >= 0;
    mod._neovaldi_text_input_update(
      ptr,
      inputEl.selectionStart ?? text.length,
      inputEl.selectionEnd ?? text.length,
      composing ? composingStart : 0,
      composing ? composingStart + composingLength : 0);
    mod._free(ptr);
  };
  // The keyboard covers the bottom of the page without resizing it: only the visual viewport
  // shrinks. The engine is told how much is covered, and the field being edited moves clear.
  // `?keyboard=<points>` stands in for a keyboard on a desktop.
  const keyboardOverride = Number(new URLSearchParams(location.search).get('keyboard')) || 0;
  const reportKeyboard = () => {
    const visible = window.visualViewport;
    let inset = 0;
    if (textInputActive) {
      inset = keyboardOverride ||
        (visible ? Math.max(0, viewport.h - visible.offsetTop - visible.height) : 0);
    }
    mod._neovaldi_set_keyboard_inset(Math.round(inset));
  };
  const placeTextInput = () => {
    if (!textInputActive || !mod._neovaldi_text_input_frame(fieldFramePtr)) return;
    const [x, y, w, h] = mod.HEAPF32.subarray(fieldFramePtr >> 2, (fieldFramePtr >> 2) + 4);
    inputEl.style.transform = `translate(${x}px, ${y}px)`;
    inputEl.style.width = `${Math.max(1, w)}px`;
    inputEl.style.height = `${Math.max(1, h)}px`;
  };
  mod.textInput = {
    begin(text, selectionStart, selectionEnd, secure) {
      textInputActive = true;
      composingStart = -1;
      inputEl.type = secure ? 'password' : 'text';
      inputEl.value = text;
      inputEl.classList.add('active');
      placeTextInput();
      inputEl.focus({ preventScroll: true });
      inputEl.setSelectionRange(selectionStart, selectionEnd);
      reportKeyboard();
    },
    select(selectionStart, selectionEnd) {
      if (textInputActive) inputEl.setSelectionRange(selectionStart, selectionEnd);
    },
    // The field's owner replaced the text while it is being edited.
    setText(text, selectionStart, selectionEnd) {
      if (!textInputActive) return;
      composingStart = -1;
      inputEl.value = text;
      inputEl.setSelectionRange(selectionStart, selectionEnd);
    },
    end() {
      textInputActive = false;
      composingStart = -1;
      reportKeyboard();
      inputEl.classList.remove('active');
      inputEl.blur();
      inputEl.value = '';
    },
  };
  if (window.visualViewport) {
    window.visualViewport.addEventListener('resize', reportKeyboard);
    window.visualViewport.addEventListener('scroll', reportKeyboard);
  }
  inputEl.addEventListener('compositionstart', () => {
    composingStart = inputEl.selectionStart ?? 0;
    composingLength = 0;
  });
  inputEl.addEventListener('compositionupdate', (ev) => { composingLength = ev.data.length; });
  inputEl.addEventListener('compositionend', () => {
    composingStart = -1;
    sendTextInput();
  });
  inputEl.addEventListener('input', sendTextInput);
  document.addEventListener('selectionchange', () => {
    if (document.activeElement === inputEl) sendTextInput();
  });
  inputEl.addEventListener('keydown', (ev) => {
    // While the input method is composing, Enter picks a candidate; it is not a return.
    if (ev.key !== 'Enter' || ev.isComposing || ev.keyCode === 229 || !textInputActive) return;
    ev.preventDefault();
    mod._neovaldi_text_input_commit();
  });
  inputEl.addEventListener('blur', () => { if (textInputActive) mod._neovaldi_text_input_cancel(); });
  // A tap or a mouse drag on the field. The browser would place the caret by the input's own
  // font, which is not the font the engine draws with, so the engine says which offset each
  // point is at. A long press is left alone: it is how the system's edit menu is asked for.
  let fieldPress = null;
  const selectFromPress = (ev) => {
    if (!fieldPress || composingStart >= 0) return;
    const head = mod._neovaldi_text_input_offset_at(ev.clientX, ev.clientY);
    const anchor = ev.shiftKey ? (inputEl.selectionStart ?? head) : fieldPress.anchor;
    requestAnimationFrame(() => {
      if (!textInputActive) return;
      inputEl.setSelectionRange(Math.min(anchor, head), Math.max(anchor, head),
                                head < anchor ? 'backward' : 'forward');
      sendTextInput();
    });
  };
  inputEl.addEventListener('pointerdown', (ev) => {
    fieldPress = {
      anchor: mod._neovaldi_text_input_offset_at(ev.clientX, ev.clientY),
      time: performance.now(),
      mouse: ev.pointerType === 'mouse',
    };
  });
  inputEl.addEventListener('pointermove', (ev) => { if (fieldPress?.mouse) selectFromPress(ev); });
  inputEl.addEventListener('pointerup', (ev) => {
    if (fieldPress && (fieldPress.mouse || performance.now() - fieldPress.time < LONG_PRESS_MS)) {
      selectFromPress(ev);
    }
    fieldPress = null;
  });
  inputEl.addEventListener('pointercancel', () => { fieldPress = null; });

  return { place: placeTextInput };
}
