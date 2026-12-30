// Text input. The engine draws the field, its caret and its selection; a control of the page's
// owns the keyboard, the input method and the system's edit menu, and is the one place the text
// and the selection are edited: an <input> for a field of one line, a <textarea> for one that
// holds several, since an <input> drops newlines. The control lies over the field, so the browser
// keeps the field above the keyboard, puts the candidate window next to it, and gives a long press
// on the field the paste menu. Every change is sent whole: text, selection, and the range the
// input method is still composing.
//
//   createTextInput({ mod, inputEl, textareaEl, keyboard }) -> { place(), owns(el), moveCaretByLine(ev) }
//     installs `mod.textInput` (begin, describe, leave, setField, select, setText, end), which the engine calls as a field
//     takes and loses focus, and listens on the two controls and the document's selection. place() moves the control over the field being edited; the frame loop calls
//     it after a step that changed the scene. owns() says whether an element is one of the
//     controls. moveCaretByLine() acts on a keydown in a field of several lines that moves by the
//     lines on screen, which are the engine's and not the control's. `keyboard.setEditing(editing)`
//     is told when a field begins and stops being edited (followViewport).
import { allocCString } from './page_engine.mjs';

// A press on the field shorter than this is a tap; a longer one asks for the system's edit menu.
const LONG_PRESS_MS = 400;
// How far a finger moves before it scrolls the text instead of tapping it.
const TOUCH_SLOP = 10;
// The values of host::TextInputKind.
const KIND_PASSWORD = 1, KIND_MULTILINE = 2;
// The keyboard for each snap::drawing::TextInputContent, where it is not the plain one. A signed
// number has no keyboard of its own: the number ones of iOS have no minus.
const INPUT_MODES = { 1: 'tel', 2: 'email', 4: 'url', 5: 'numeric', 6: 'decimal', 8: 'numeric' };
// The label of the return key for each snap::drawing::TextInputReturnKey, of those a browser has.
const RETURN_KEYS = { 1: 'done', 2: 'go', 3: 'go', 4: 'next', 5: 'search', 6: 'send', 7: 'next' };
// The values of snap::drawing::TextCaretMotion.
const PREVIOUS_LINE = 0, NEXT_LINE = 1, LINE_START = 2, LINE_END = 3;

// The move by lines a key makes, if it makes one. With Command the horizontal arrows are Home and
// End; the vertical ones go to the ends of the text, which the control knows itself.
function lineMotionOf(ev) {
  if (ev.ctrlKey || ev.altKey) return undefined;
  if (ev.metaKey) return { ArrowLeft: LINE_START, ArrowRight: LINE_END }[ev.key];
  return { ArrowUp: PREVIOUS_LINE, ArrowDown: NEXT_LINE, Home: LINE_START, End: LINE_END }[ev.key];
}

export function createTextInput({ mod, inputEl, textareaEl, keyboard }) {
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
  // Where a press put the selection, until it is made. The browser places its own caret once the
  // press is over, so the engine's has to come after it, a frame later; what is typed before then
  // must still go where the press was.
  let placement = null;
  const dropPlacement = () => {
    if (placement) cancelAnimationFrame(placement.frame);
    placement = null;
  };
  const settlePlacement = () => {
    if (!placement) return;
    const { anchor, head } = placement;
    dropPlacement();
    // Moving the caret would break off what the input method composes.
    if (active && composingStart < 0) selectTo(anchor, head);
  };
  const placeLater = (anchor, head) => {
    dropPlacement();
    placement = { anchor, head, frame: requestAnimationFrame(settlePlacement) };
  };
  const selectionAnchor = () =>
    (active.selectionDirection === 'backward' ? active.selectionEnd : active.selectionStart);
  const selectionHead = () =>
    (active.selectionDirection === 'backward' ? active.selectionStart : active.selectionEnd);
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
  // Asks for the keyboard the field wants.
  const configure = (control, kind, content, returnKey) => {
    if (control === inputEl) inputEl.type = kind === KIND_PASSWORD ? 'password' : 'text';
    control.inputMode = INPUT_MODES[content] ?? '';
    control.enterKeyHint = RETURN_KEYS[returnKey] ?? (control === textareaEl ? 'enter' : 'done');
  };
  // Ends what the input method is composing, which belongs to the field being left: it would
  // otherwise go on in the next one, or be put there when it ends. Its text is already in the
  // field, with the last input event.
  const endComposition = () => {
    if (composingStart < 0) return;
    const control = active;
    active = null;
    control.blur();
    composingStart = -1;
  };
  mod.textInput = {
    begin(text, selectionStart, selectionEnd, kind, content, returnKey) {
      const previous = active;
      dropPlacement();
      endComposition();
      active = kind === KIND_MULTILINE ? textareaEl : inputEl;
      composingStart = -1;
      configure(active, kind, content, returnKey);
      // Until the app says what it is for, which stays so for as long as the field is edited.
      active.autocomplete = 'off';
      active.value = text;
      active.classList.add('active');
      placeTextInput();
      active.focus({ preventScroll: true });
      active.setSelectionRange(selectionStart, selectionEnd);
      // After the new one has the focus, so that the keyboard stays up from field to field.
      if (previous && previous !== active) release(previous);
      keyboard.setEditing(true);
    },
    // What the field being edited is for, by the names that `autocomplete` has: the browser may offer to fill it in.
    describe(purpose) { if (active) active.autocomplete = purpose; },
    // As when the user puts the keyboard away.
    leave() { active?.blur(); },
    // The field being edited changed what it asks for: a password is shown, or hidden again.
    setField(kind, content, returnKey) {
      if (!active) return;
      const { selectionStart, selectionEnd, selectionDirection } = active;
      configure(active, kind, content, returnKey);
      // A control that changes its type puts the caret at an end.
      active.setSelectionRange(selectionStart, selectionEnd, selectionDirection);
    },
    select(selectionStart, selectionEnd) {
      dropPlacement();
      active?.setSelectionRange(selectionStart, selectionEnd);
    },
    // The field's owner replaced the text while it is being edited.
    setText(text, selectionStart, selectionEnd) {
      if (!active) return;
      dropPlacement();
      composingStart = -1;
      active.value = text;
      active.setSelectionRange(selectionStart, selectionEnd);
    },
    end() {
      const ended = active;
      dropPlacement();
      active = null;
      composingStart = -1;
      keyboard.setEditing(false);
      if (ended) release(ended);
    },
  };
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
    const head = mod._neovaldi_text_input_offset_at(ev.clientX, ev.clientY);
    const anchor = ev.shiftKey ? (selectionAnchor() ?? head) : fieldPress.anchor;
    placeLater(anchor, head);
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
    // Not every keyboard sends a keydown before what it types.
    control.addEventListener('beforeinput', settlePlacement);
    control.addEventListener('input', sendTextInput);
    control.addEventListener('keydown', (ev) => {
      settlePlacement();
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
