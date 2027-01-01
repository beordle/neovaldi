// The engine viewport: how large the canvas is, how dense, and which of its edges system UI covers.
//
//   createViewport(canvas, safeAreaProbe) -> viewport
//     viewport.w, .h, .dpr      engine points and backing-store density, .perScreenPixel how many
//                               of its pixels a pixel of the screen shows; the same object is
//                               updated in place, so other modules may keep a reference to it
//     viewport.refresh()        reads the window again; true when w, h or dpr changed
//     viewport.applyToCanvas()  sizes the canvas backing store to w × h × dpr
//     viewport.readSafeArea()   { top, right, bottom, left } in points, and how much of the bottom
//                               is under the browser's toolbar (coveredBottom)
//   followViewport(mod, viewport) -> { sync(), setEditing(editing) }
//     tells the engine what covers the page, its safe area and the on-screen keyboard, and keeps
//     the engine and the canvas at the window's size. What covers the page can only be the
//     keyboard while a field is edited, which setEditing() says. The frame loop calls sync() before each step: it catches a change of density alone

// A negative layout mode lets the engine pick the phone or desktop layout from the width.
export const AUTO_LAYOUT = -1;

const SMOOTH_DENSITY = 2;
const MAX_DENSITY = 3;
// What every WebGPU device can make a texture of, and what a frame may cost in pixels.
const MAX_SIDE = 8192;
const MAX_PIXELS = 24e6;

/**
 * How many pixels are drawn for a CSS pixel of a page of `w` x `h` on a screen of `density`, and
 * how many of them for a pixel of the screen (`perScreenPixel`). That is a whole number, so that
 * text and glass rims land on the screen's pixels: with one between, the browser would draw
 * everything a second time, blurred. On a coarse screen it is more than one, for smoother edges,
 * unless the page is so large that this costs too much.
 */
export function renderedDensity(density, w, h) {
  const fits = (d) => Math.max(w, h) * d <= MAX_SIDE && w * h * d * d <= MAX_PIXELS;
  let perScreenPixel = Math.max(1, Math.ceil(SMOOTH_DENSITY / density - 1e-6));
  // The engine draws at least a pixel for a point.
  const isTooFine = (n) => density * n > MAX_DENSITY || !fits(density * n);
  while (perScreenPixel > 1 && isTooFine(perScreenPixel) && density * (perScreenPixel - 1) > 1 - 1e-6) perScreenPixel--;
  const dpr = Math.max(1, Math.min(density * perScreenPixel, MAX_DENSITY, MAX_SIDE / Math.max(w, h)));
  return { dpr, perScreenPixel };
}

export function createViewport(canvas, safeAreaProbe) {
  // The engine viewport is the browser viewport, one engine point per CSS pixel. The backing
  // store is supersampled on low-density displays and capped on very dense ones.
  // iOS shows the page on more of the screen than the window it reports (`navigator.standalone`
  // exists only there). Installed, the window is one status bar short of the screen. In a
  // Safari tab the page also shows through behind the floating toolbar, below the window. In
  // both cases the canvas is made as tall as the screen so the wallpaper continues there, and
  // the part below the window is reported to the engine as covered, like a safe-area inset.
  let coveredBottom = 0;
  function fitCanvas() {
    let w = window.innerWidth;
    let h = window.innerHeight;
    coveredBottom = 0;
    const portrait = window.matchMedia('(orientation: portrait)').matches;
    const longSide = Math.max(screen.width, screen.height);
    const shortSide = Math.min(screen.width, screen.height);
    if (navigator.standalone === true) {
      w = Math.max(w, portrait ? shortSide : longSide);
      h = Math.max(h, portrait ? longSide : shortSide);
    } else if (navigator.standalone === false && portrait && longSide > h) {
      coveredBottom = longSide - h;
      h = longSide;
    }
    canvas.style.width = `${w}px`;
    canvas.style.height = `${h}px`;
    return { w, h };
  }
  function read() {
    const size = fitCanvas();
    const w = Math.max(1, Math.round(size.w));
    const h = Math.max(1, Math.round(size.h));
    return { w, h, ...renderedDensity(window.devicePixelRatio || 2, w, h) };
  }

  // The engine draws edge to edge; it is told which edges system UI covers so content avoids them.
  // `?safe=top,right,bottom,left,coveredBottom` overrides the insets, to try a notched layout on a desktop.
  const safeAreaOverride = new URLSearchParams(location.search).get('safe');

  const viewport = {
    ...read(),
    refresh() {
      const next = read();
      if (Object.keys(next).every((key) => next[key] === viewport[key])) return false;
      Object.assign(viewport, next);
      return true;
    },
    applyToCanvas() {
      canvas.width = Math.round(viewport.w * viewport.dpr);
      canvas.height = Math.round(viewport.h * viewport.dpr);
    },
    readSafeArea() {
      if (safeAreaOverride) {
        const [top = 0, right = 0, bottom = 0, left = 0, coveredBottom = 0] = safeAreaOverride.split(',').map(Number);
        return { top, right, bottom, left, coveredBottom };
      }
      const style = getComputedStyle(safeAreaProbe);
      return {
        top: parseFloat(style.paddingTop) || 0,
        right: parseFloat(style.paddingRight) || 0,
        // Content keeps a small gap above the browser toolbar rather than touching it.
        bottom: (parseFloat(style.paddingBottom) || 0) + (coveredBottom > 0 ? coveredBottom + 14 : 0),
        left: parseFloat(style.paddingLeft) || 0,
        coveredBottom,
      };
    },
  };
  return viewport;
}

/** How much of the page the keyboard on the screen covers, for an app that asks: the service "keyboard" of page_services.mjs. */
class CoveredByKeyboard extends EventTarget {
  #height = 0;

  _tell(height) {
    if (height === this.#height) return;
    this.#height = height;
    this.dispatchEvent(new Event('change'));
  }

  /** changes({}, call)    tells `{ height }` in points each time that it comes, goes or changes */
  changes(values, call) {
    return new Promise((ended) => {
      this.addEventListener('change', () => call.tell({ height: this.#height }), { signal: call.signal });
      call.signal.addEventListener('abort', ended);
    });
  }
}
export const covered = new CoveredByKeyboard();

/** Tells the engine whether the system is set to show less motion, now and whenever that changes. */
export function followReducedMotion(mod) {
  const query = window.matchMedia('(prefers-reduced-motion: reduce)');
  const report = () => mod._neovaldi_set_reduced_motion(query.matches ? 1 : 0);
  report();
  query.addEventListener('change', report);
}

/** Tells the engine whether the system is set to dark, now and whenever that changes. */
export function followDarkMode(mod) {
  const query = window.matchMedia('(prefers-color-scheme: dark)');
  // A Wasm module built before this export has no appearance to follow.
  const report = () => mod._neovaldi_set_dark_mode?.(query.matches ? 1 : 0);
  report();
  query.addEventListener('change', report);
}

export function followViewport(mod, viewport) {
  const applySafeArea = () => {
    const safe = viewport.readSafeArea();
    mod._neovaldi_set_safe_area(safe.top, safe.right, safe.bottom, safe.left);
  };
  applySafeArea();
  const applyScreenPixel = () => mod._neovaldi_set_pixels_per_screen_pixel(viewport.perScreenPixel);
  applyScreenPixel();

  // The keyboard covers the bottom of the page without resizing it: only the visual viewport
  // shrinks. The engine is told how much of the canvas is covered, and the field being edited
  // moves clear. `?keyboard=<points>` stands in for a keyboard on a desktop.
  const keyboardOverride = Number(new URLSearchParams(location.search).get('keyboard')) || 0;
  let editing = false;
  const applyKeyboard = () => {
    const visible = window.visualViewport;
    let inset = 0;
    if (editing) {
      inset = keyboardOverride ||
        (visible ? Math.max(0, viewport.h - visible.offsetTop - visible.height) : 0);
    }
    mod._neovaldi_set_keyboard_inset(Math.round(inset));
    covered._tell(Math.round(inset));
  };
  window.visualViewport?.addEventListener('resize', applyKeyboard);
  window.visualViewport?.addEventListener('scroll', applyKeyboard);

  let dirty = false;
  const applyViewportNow = () => {
    dirty = false;
    // The window is read first: how much of the canvas is covered is part of the safe area.
    const changed = viewport.refresh();
    applySafeArea();
    if (!changed) return;
    // Measured from the bottom of the canvas, which has moved.
    applyKeyboard();
    viewport.applyToCanvas();
    applyScreenPixel();
    mod._neovaldi_set_viewport(viewport.w, viewport.h, viewport.dpr, AUTO_LAYOUT);
  };
  // Coalesce resize bursts into the next animation frame so canvas backing-store reallocation
  // and `_neovaldi_set_viewport` happen atomically right before `_neovaldi_step_frame` + GPU draw.
  const markDirty = () => {
    dirty = true;
    mod.requestFrame();
  };
  window.addEventListener('resize', markDirty);
  window.addEventListener('orientationchange', markDirty);
  // Nothing should be able to scroll the page, but a stray scroll would misplace every touch.
  window.addEventListener('scroll', () => window.scrollTo(0, 0));

  // The density can change alone, as when the window is dragged to another display, with no
  // `resize`. A `resolution` media query tells of it, once: each one is about the density it was
  // made with. Not every way a browser has to change it tells the query, and reading it costs
  // nothing, so it is read in each frame as well.
  let density = window.devicePixelRatio;
  const watchDensity = () => {
    window.matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`).addEventListener('change', () => {
      markDirty();
      watchDensity();
    }, { once: true });
  };
  watchDensity();
  return {
    setEditing(value) {
      editing = value;
      applyKeyboard();
    },
    sync() {
      if (window.devicePixelRatio !== density) {
        density = window.devicePixelRatio;
        dirty = true;
      }
      if (!dirty) return;
      applyViewportNow();
    },
  };
}
