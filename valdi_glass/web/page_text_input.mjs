// Text input. The engine draws the field, its caret and its selection; a control of the page's
// owns the keyboard, the input method and the system's edit menu, and is the one place the text
// and the selection are edited: an <input> for a field of one line, a <textarea> for one that
// holds several, since an <input> drops newlines. The control lies over the field, so the browser
// keeps the field above the keyboard, puts the candidate window next to it, and gives a long press
// on the field the paste menu. Every change is sent whole: text, selection, and the range the
// input method is still composing.
//
//   createTextInput({ mod, inputEl, textareaEl, viewport }) -> { place(), owns(el), moveCaretByLine(ev) }
//     installs `mod.textInput` (begin, select, setText, end), which the engine calls as a field
//     takes and loses focus, and listens on the two controls, the document's selection and the
//     visual viewport. place() moves the control over the field being edited; the frame loop calls
//     it after a step that changed the scene. owns() says whether an element is one of the
//     controls. moveCaretByLine() acts on a keydown in a field of several lines that moves by the
//     lines on screen, which are the engine's and not the control's. `viewport.h` is what the
//     keyboard's cover is measured against.
import { allocCString } from './page_engine.mjs';

// A press on the field shorter than this is a tap; a longer one asks for the system's edit menu.
const LONG_PRESS_MS = 400;
// How far a finger moves before it scrolls the text instead of tapping it.
const TOUCH_SLOP = 10;
// The values of host::TextInputKind.
const KIND_PASSWORD = 1, KIND_MULTILINE = 2;
// The values of snap::drawing::TextCaretMotion.
const PREVIOUS_LINE = 0, NEXT_LINE = 1, LINE_START = 2, LINE_END = 3;

// The move by lines a key makes, if it makes one. With Command the horizontal arrows are Home and
// End; the vertical ones go to the ends of the text, which the control knows itself.
function lineMotionOf(ev) {
  if (ev.ctrlKey || ev.altKey) return undefined;
  if (ev.metaKey) return { ArrowLeft: LINE_START, ArrowRight: LINE_END }[ev.key];
  return { ArrowUp: PREVIOUS_LINE, ArrowDown: NEXT_LINE, Home: LINE_START, End: LINE_END }[ev.key];
}

export function createTextInput({ mod, inputEl, textareaEl, viewport }) {
  const controls = [inputEl, textareaEl];
  const fieldFramePtr = mod._malloc(16);
  // The control of the field being edited, null while none is.
  let active = null;
  let composingStart = -1;
  let composingLength = 0;
  const sendTextInput = () => {
    if (!active) return;
    const text = active.value;
    const ptr = allocCString(mod, text);
    const composing = composingStart >= 0;
    mod._neovaldi_text_input_update(
      ptr,
      active.selectionStart ?? text.length,
      active.selectionEnd ?? text.length,
      composing ? composingStart : 0,
      composing ? composingStart + composingLength : 0);
    mod._free(ptr);
  };
  // Selects from `anchor`, which stays, to `head`, which moves.
  const selectTo = (anchor, head) => {
    active.setSelectionRange(Math.min(anchor, head), Math.max(anchor, head),
                             head < anchor ? 'backward' : 'forward');
    sendTextInput();
  };
  const selectionAnchor = () =>
    (active.selectionDirection === 'backward' ? active.selectionEnd : active.selectionStart);
  const selectionHead = () =>
    (active.selectionDirection === 'backward' ? active.selectionStart : active.selectionEnd);
  // The keyboard covers the bottom of the page without resizing it: only the visual viewport
  // shrinks. The engine is told how much is covered, and the field being edited moves clear.
  // `?keyboard=<points>` stands in for a keyboard on a desktop.
  const keyboardOverride = Number(new URLSearchParams(location.search).get('keyboard')) || 0;
  const reportKeyboard = () => {
    const visible = window.visualViewport;
    let inset = 0;
    if (active) {
      inset = keyboardOverride ||
        (visible ? Math.max(0, viewport.h - visible.offsetTop - visible.height) : 0);
    }
    mod._neovaldi_set_keyboard_inset(Math.round(inset));
  };
  const placeTextInput = () => {
    if (!active || !mod._neovaldi_text_input_frame(fieldFramePtr)) return;
    const [x, y, w, h] = mod.HEAPF32.subarray(fieldFramePtr >> 2, (fieldFramePtr >> 2) + 4);
    active.style.transform = `translate(${x}px, ${y}px)`;
    active.style.width = `${Math.max(1, w)}px`;
    active.style.height = `${Math.max(1, h)}px`;
  };
  // Puts a control away. It is no longer the active one, so its blur ends nothing.
  const release = (control) => {
    control.classList.remove('active');
    control.blur();
    control.value = '';
  };
  mod.textInput = {
    begin(text, selectionStart, selectionEnd, kind) {
      const previous = active;
      active = kind === KIND_MULTILINE ? textareaEl : inputEl;
      composingStart = -1;
      if (active === inputEl) inputEl.type = kind === KIND_PASSWORD ? 'password' : 'text';
      active.value = text;
      active.classList.add('active');
      placeTextInput();
      active.focus({ preventScroll: true });
      active.setSelectionRange(selectionStart, selectionEnd);
      // After the new one has the focus, so that the keyboard stays up from field to field.
      if (previous && previous !== active) release(previous);
      reportKeyboard();
    },
    select(selectionStart, selectionEnd) {
      active?.setSelectionRange(selectionStart, selectionEnd);
    },
    // The field's owner replaced the text while it is being edited.
    setText(text, selectionStart, selectionEnd) {
      if (!active) return;
      composingStart = -1;
      active.value = text;
      active.setSelectionRange(selectionStart, selectionEnd);
    },
    end() {
      const ended = active;
      active = null;
      composingStart = -1;
      reportKeyboard();
      if (ended) release(ended);
    },
  };
  if (window.visualViewport) {
    window.visualViewport.addEventListener('resize', reportKeyboard);
    window.visualViewport.addEventListener('scroll', reportKeyboard);
  }
  document.addEventListener('selectionchange', () => {
    if (active && document.activeElement === active) sendTextInput();
  });

  // A tap or a mouse drag on the field. The browser would place the caret by the control's own
  // font, which is not the font the engine draws with, so the engine says which offset each
  // point is at. A long press is left alone: it is how the system's edit menu is asked for. A
  // finger that moves scrolls text that has more than the field shows.
  let fieldPress = null;
  const selectFromPress = (ev) => {
    if (!fieldPress || !active || composingStart >= 0) return;
    const control = active;
    const head = mod._neovaldi_text_input_offset_at(ev.clientX, ev.clientY);
    const anchor = ev.shiftKey ? (selectionAnchor() ?? head) : fieldPress.anchor;
    requestAnimationFrame(() => {
      if (active === control) selectTo(anchor, head);
    });
  };
  const scrollFromPress = (ev) => {
    if (!fieldPress.scrolls &&
        Math.hypot(ev.clientX - fieldPress.x, ev.clientY - fieldPress.y) < TOUCH_SLOP) return;
    fieldPress.scrolls = true;
    mod._neovaldi_text_input_scroll(fieldPress.x - ev.clientX, fieldPress.y - ev.clientY);
    fieldPress.x = ev.clientX;
    fieldPress.y = ev.clientY;
  };

  for (const control of controls) {
    control.addEventListener('compositionstart', () => {
      composingStart = control.selectionStart ?? 0;
      composingLength = 0;
    });
    control.addEventListener('compositionupdate', (ev) => { composingLength = ev.data.length; });
    control.addEventListener('compositionend', () => {
      composingStart = -1;
      sendTextInput();
    });
    control.addEventListener('input', sendTextInput);
    control.addEventListener('keydown', (ev) => {
      // While the input method is composing, Enter picks a candidate; it is not a return.
      if (ev.key !== 'Enter' || ev.isComposing || ev.keyCode === 229 || control !== active) return;
      // A return that types a newline is left to the control, which knows how to undo it.
      if (!mod._neovaldi_text_input_commit()) ev.preventDefault();
    });
    control.addEventListener('blur', () => { if (control === active) mod._neovaldi_text_input_cancel(); });
    control.addEventListener('pointerdown', (ev) => {
      fieldPress = {
        anchor: mod._neovaldi_text_input_offset_at(ev.clientX, ev.clientY),
        time: performance.now(),
        mouse: ev.pointerType === 'mouse',
        scrolls: false,
        x: ev.clientX,
        y: ev.clientY,
      };
      // A selection goes on past the field's edge, and brings the text along.
      if (fieldPress.mouse) control.setPointerCapture(ev.pointerId);
    });
    control.addEventListener('pointermove', (ev) => {
      if (!fieldPress) return;
      if (fieldPress.mouse) selectFromPress(ev);
      else scrollFromPress(ev);
    });
    control.addEventListener('pointerup', (ev) => {
      if (fieldPress && !fieldPress.scrolls &&
          (fieldPress.mouse || performance.now() - fieldPress.time < LONG_PRESS_MS)) {
        selectFromPress(ev);
      }
      fieldPress = null;
    });
    control.addEventListener('pointercancel', () => { fieldPress = null; });
    control.addEventListener('wheel', (ev) => {
      ev.preventDefault();
      if (ev.ctrlKey) return;
      const points = ev.deltaMode === 1 ? 20 : (ev.deltaMode === 2 ? control.clientHeight : 1);
      mod._neovaldi_text_input_scroll(ev.deltaX * points, ev.deltaY * points);
    }, { passive: false });
  }

  return {
    place: placeTextInput,
    owns(el) {
      return controls.includes(el);
    },
    moveCaretByLine(ev) {
      const motion = lineMotionOf(ev);
      if (active !== textareaEl || motion === undefined) return;
      ev.preventDefault();
      const head = mod._neovaldi_text_input_offset_after(selectionHead(), motion);
      selectTo(ev.shiftKey ? selectionAnchor() : head, head);
    },
  };
}
