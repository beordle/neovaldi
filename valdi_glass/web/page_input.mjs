// Pointer and wheel input for the engine.
//
//   blockPageZoom()
//     keeps the browser from zooming the page; needs nothing, call once
//   createPointerInput({ mod, canvas, viewport }) -> { flush(), discardWheel() }
//     listens on `canvas`. Downs, ups and cancels reach the engine as they happen; moves and
//     wheel distances are held until the frame they ask for, whose flush() delivers them (the
//     move, then the wheel) before the engine steps. discardWheel() forgets the wheel
//     distance held, for frames in which the engine does not step. `viewport.h` is the page a
//     wheel that counts in pages scrolls by.
//
//     A second finger is told beside the first, and so is a zoom with the wheel or a trackpad: as
//     two fingers around the pointer.
//
//     A mouse or a pen with no button down hovers: the engine is told where, and tells the page
//     the pointer's shape through `mod.setCursor`, which is installed here. A finger never
//     hovers, so nothing is left hovered where a finger tapped.

// Page zoom would break the one-point-per-pixel mapping. The viewport meta tag covers touch
// browsers that honor it; these cover Safari's pinch gesture and desktop shortcuts.
export function blockPageZoom() {
  for (const type of ['gesturestart', 'gesturechange', 'gestureend', 'dblclick', 'contextmenu']) {
    document.addEventListener(type, (ev) => ev.preventDefault(), { passive: false });
  }
  window.addEventListener('keydown', (ev) => {
    if ((ev.ctrlKey || ev.metaKey) && ['+', '-', '=', '0'].includes(ev.key)) ev.preventDefault();
  });
}

// Actions of neovaldi_pointer_event.
const POINTER_DOWN = 0, POINTER_UP = 1, POINTER_MOVE = 2, POINTER_CANCEL = 3, POINTER_LEFT = 98, POINTER_HOVER = 99;
// Actions of neovaldi_pointer_pair_event.
const PAIR_ADDED = 0, PAIR_REMOVED = 1, PAIR_MOVED = 2;
// The CSS cursor of each host::CursorShape.
const CURSORS = ['default', 'pointer', 'text'];

export function createPointerInput({ mod, canvas, viewport }) {
  let isPointerDown = false;
  let activePointerId = null;
  const toPt = (ev) => ({ x: ev.clientX, y: ev.clientY });
  const hovers = (ev) => ev.pointerType !== 'touch';
  mod.setCursor = (shape) => { canvas.style.cursor = CURSORS[shape] || 'default'; };

  // Where the pointer that is down was last seen, for an end that does not say where it is.
  let lastPointerPt = { x: 0, y: 0 };
  // A second finger beside the one that is down: { id, x, y }. A third is ignored.
  let second = null;
  const tellPair = (action, index, time) => mod._neovaldi_pointer_pair_event(
    action, lastPointerPt.x, lastPointerPt.y, second.x, second.y, index, time || performance.now());
  canvas.addEventListener('pointerdown', (ev) => {
    endPinch();
    if (isPointerDown && second === null && !hovers(ev)) {
      flushPendingMove();
      canvas.setPointerCapture(ev.pointerId);
      second = { id: ev.pointerId, ...toPt(ev) };
      tellPair(PAIR_ADDED, 1, ev.timeStamp);
      return;
    }
    if (isPointerDown || ev.isPrimary === false) return;
    canvas.setPointerCapture(ev.pointerId);
    // A finger on a screen that also has a mouse: what the mouse hovered is hovered no longer.
    if (!hovers(ev)) mod._neovaldi_pointer_event(POINTER_LEFT, 0, 0, 0);
    isPointerDown = true;
    activePointerId = ev.pointerId;
    const p = toPt(ev);
    lastPointerPt = p;
    mod._neovaldi_pointer_event(POINTER_DOWN, p.x, p.y, ev.timeStamp || performance.now());
  });

  // The browser would take the focus from the control text is typed into, and put the keyboard
  // away, at any press on the canvas, which has nothing to focus. Which presses end the editing
  // is the engine's to say.
  canvas.addEventListener('mousedown', (ev) => ev.preventDefault());

  // A touch panel reports moves faster than the screen refreshes, and each one handed to
  // the engine re-renders the app. Only the newest move matters for the next frame, so
  // moves are held and the latest is delivered once per frame, before the engine steps.
  let pendingMove = null;
  const flushPendingMove = () => {
    if (pendingMove === null) return;
    const move = pendingMove;
    pendingMove = null;
    if (second !== null) {
      tellPair(PAIR_MOVED, 0, move.time);
      return;
    }
    if (move.action === POINTER_HOVER) mod.nativeApp?.hover(move.x, move.y);
    mod._neovaldi_pointer_event(move.action, move.x, move.y, move.time);
  };

  canvas.addEventListener('pointermove', (ev) => {
    const p = toPt(ev);
    if (isPointerDown && ev.pointerId === activePointerId) {
      lastPointerPt = p;
      pendingMove = { action: POINTER_MOVE, x: p.x, y: p.y, time: ev.timeStamp || performance.now() };
    } else if (second !== null && ev.pointerId === second.id) {
      Object.assign(second, p);
      pendingMove = { action: POINTER_MOVE, x: lastPointerPt.x, y: lastPointerPt.y, time: ev.timeStamp || performance.now() };
    } else if (!isPointerDown && hovers(ev)) {
      pendingMove = { action: POINTER_HOVER, x: p.x, y: p.y, time: 0 };
    }
    if (pendingMove !== null) mod.requestFrame();
  });
  canvas.addEventListener('pointerleave', (ev) => {
    if (isPointerDown || !hovers(ev)) return;
    pendingMove = { action: POINTER_LEFT, x: 0, y: 0, time: 0 };
    mod.requestFrame();
  });

  const endPointer = (ev, action, at) => {
    const isSecond = second !== null && ev.pointerId === second.id;
    if (!isPointerDown || (ev.pointerId !== activePointerId && !isSecond)) return;
    // The engine must see where the finger last was before it sees it lift.
    flushPendingMove();
    if (second !== null) {
      // The other finger goes on alone, or is taken away by an event of its own.
      tellPair(PAIR_REMOVED, isSecond ? 1 : 0, ev.timeStamp);
      if (!isSecond) {
        activePointerId = second.id;
        lastPointerPt = { x: second.x, y: second.y };
      }
      second = null;
      return;
    }
    isPointerDown = false;
    activePointerId = null;
    const p = at || toPt(ev);
    mod._neovaldi_pointer_event(action, p.x, p.y, ev.timeStamp || performance.now());
  };
  canvas.addEventListener('pointerup', (ev) => endPointer(ev, POINTER_UP));
  canvas.addEventListener('pointercancel', (ev) => endPointer(ev, POINTER_CANCEL));
  // The capture can be taken away with neither of the two: then no up will come to the
  // canvas, and the engine would hold the finger down, and every later one off, for good.
  // After an up or a cancel this event comes too, and finds the pointer already ended.
  canvas.addEventListener('lostpointercapture', (ev) => endPointer(ev, POINTER_CANCEL, lastPointerPt));

  // Zooming with a wheel is told to the engine as two fingers around the pointer, which it knows
  // what to do with. They leave when the wheel has been still for a moment.
  const PINCH_RADIUS = 60, PINCH_END_MS = 200;
  let wheelPinch = null;
  function endPinch() {
    const pinched = wheelPinch;
    if (pinched === null) return;
    wheelPinch = null;
    clearTimeout(pinched.timer);
    flushPinch(pinched);
    const { x, y, radius } = pinched;
    mod._neovaldi_pointer_pair_event(PAIR_REMOVED, x - radius, y, x + radius, y, 1, performance.now());
    mod._neovaldi_pointer_event(POINTER_UP, x - radius, y, performance.now());
  }
  function flushPinch(pinched) {
    if (pinched === null || !pinched.changed) return;
    pinched.changed = false;
    const { x, y, radius } = pinched;
    mod._neovaldi_pointer_pair_event(PAIR_MOVED, x - radius, y, x + radius, y, 0, performance.now());
  }
  function pinch(ev) {
    if (isPointerDown) return;
    // Fingers that came together or left the page start again.
    if (wheelPinch !== null && (wheelPinch.radius < 10 || wheelPinch.radius > 600)) endPinch();
    if (wheelPinch === null) {
      const { x, y } = toPt(ev);
      wheelPinch = { x, y, radius: PINCH_RADIUS, changed: false, timer: 0 };
      mod._neovaldi_pointer_event(POINTER_DOWN, x - PINCH_RADIUS, y, performance.now());
      mod._neovaldi_pointer_pair_event(PAIR_ADDED, x - PINCH_RADIUS, y, x + PINCH_RADIUS, y, 1, performance.now());
    }
    // A wheel turns by a hundred at a time, a trackpad by a few.
    wheelPinch.radius *= Math.exp(-Math.max(-50, Math.min(50, ev.deltaY)) * 0.01);
    wheelPinch.changed = true;
    clearTimeout(wheelPinch.timer);
    wheelPinch.timer = setTimeout(endPinch, PINCH_END_MS);
    mod.requestFrame();
  }

  // Wheel events arrive several to a frame from a trackpad, and each one runs the scroll
  // through the engine. Their distances add, so they are summed and delivered once per
  // frame, like the moves above, at the newest position and time.
  let pendingWheel = null;
  const flushPendingWheel = () => {
    if (pendingWheel === null) return;
    const wheel = pendingWheel;
    pendingWheel = null;
    // A map, say, has its own use for it.
    if (mod.nativeApp?.wheel(wheel.x, wheel.y, wheel.dx, wheel.dy)) return;
    mod._neovaldi_wheel_event(wheel.x, wheel.y, wheel.dx, wheel.dy, wheel.time);
  };
  canvas.addEventListener('wheel', (ev) => {
    ev.preventDefault();
    // Ctrl+wheel is the browser's zoom gesture, and what it makes of a trackpad pinch.
    if (ev.ctrlKey) {
      pinch(ev);
      return;
    }
    const modeMult = ev.deltaMode === 1 ? 20 : (ev.deltaMode === 2 ? viewport.h * 0.85 : 1);
    if (pendingWheel === null) pendingWheel = { x: 0, y: 0, dx: 0, dy: 0, time: 0 };
    pendingWheel.x = ev.clientX;
    pendingWheel.y = ev.clientY;
    pendingWheel.dx += ev.deltaX * modeMult;
    pendingWheel.dy += ev.deltaY * modeMult;
    pendingWheel.time = ev.timeStamp || performance.now();
    mod.requestFrame();
  }, { passive: false });

  return {
    flush() {
      flushPendingMove();
      flushPinch(wheelPinch);
      flushPendingWheel();
    },
    discardWheel() {
      pendingWheel = null;
    },
  };
}
