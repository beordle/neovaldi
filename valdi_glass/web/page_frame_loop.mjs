// The frame loop: once per animation frame, held input is delivered, the engine steps, and a
// scene that changed is drawn. While nothing moves there are no frames: a page at rest does not
// wake the processor.
//
//   startFrameLoop({ mod, rhi, viewport, input, tilt, textInput, accessibility, appearance, debug, beforeStep, onEngineStopped })
//     installs `mod.requestFrame()`, which has a frame come. The engine calls it for whatever
//     happens to it, and the parts of the page for what they hold until the next frame. Between
//     frames the engine is asked how long it can wait (neovaldi_next_step_delay), so its timers
//     are kept too.
//     mod         the engine; its exports are looked up on `mod` at each call, so a harness that
//                 replaced one before the loop started is the one called
//     rhi         the compositor: ready, renderWasmScene, presentLastFrame, onDeviceRestored (set here)
//     viewport    { sync() }                called before each step
//     input       { flush(), discardWheel() }  held moves and wheel, delivered before the step;
//                                           the wheel is dropped while there is no GPU device
//     textInput   { place() }               called after a step that changed the scene
//     accessibility { sync() }              called after every step
//     appearance  { matchWallpaper(hIdx) }  called with each scene drawn
//     debug       { frame(), drawn(hIdx) }
//     beforeStep()                         called before each step with all input delivered, when given
//     onEngineStopped(reason)               called once if the engine aborts, traps or exits;
//                                           the loop has ended and asks for no more frames
export function startFrameLoop({ mod, rhi, viewport, input, tilt, textInput, accessibility, appearance, debug, beforeStep, onEngineStopped }) {
  let lastTs = 0;

  // The frame that is coming, if one is; and the timer that will ask for one, if one is set.
  let frameComes = false;
  let timer = 0;
  mod.requestFrame = () => {
    if (frameComes || stopped) return;
    clearTimeout(timer);
    frameComes = true;
    requestAnimationFrame(frame);
  };

  // The engine renders only when something changed, so the canvas would otherwise keep
  // whatever the browser last has for it. The page being shown again can leave it blank,
  // so the last frame is presented again for a couple of frames afterwards.
  const REPRESENT_FRAMES = 2;
  let representFrames = 0;
  const representSoon = () => {
    representFrames = REPRESENT_FRAMES;
    mod.requestFrame();
  };
  document.addEventListener('visibilitychange', representSoon);
  window.addEventListener('pageshow', representSoon);

  // The GPU device can be taken away (iOS does it to pages in the background). The RHI
  // replaces it; what the old one held is gone, so the engine is told to present its
  // scene and upload both atlases again in full.
  rhi.onDeviceRestored = () => {
    mod._neovaldi_invalidate_presentation();
    representSoon();
  };

  // The engine can end for good: it aborts (Emscripten calls Module.onAbort and throws a
  // WebAssembly.RuntimeError), traps (a RuntimeError too) or exits (an ExitStatus). Its memory
  // is then in no state to be stepped again, and every later call would fail or misbehave the
  // same way, so the loop ends and the page is told, once.
  let stopped = false;
  const stop = (reason) => {
    if (stopped) return;
    stopped = true;
    console.error('Engine stopped', reason);
    onEngineStopped(reason);
  };
  const isEngineGone = (err) => err instanceof WebAssembly.RuntimeError || err?.name === 'ExitStatus';
  // An abort outside a frame (in an input handler, say) is seen here only.
  const onAbortBefore = mod.onAbort;
  mod.onAbort = (what) => {
    onAbortBefore?.(what);
    stop(`Aborted(${what})`);
  };

  // Has the next frame come when the engine needs it. A browser counts a timer longer than this
  // as none.
  const LONGEST_TIMER_MS = 0x7fffffff;
  function rest() {
    if (frameComes || stopped) return;
    if (!rhi.ready || representFrames > 0) {
      mod.requestFrame();
      return;
    }
    const wait = mod._neovaldi_next_step_delay();
    if (wait === 0) {
      mod.requestFrame();
    } else if (wait > 0) {
      clearTimeout(timer);
      timer = setTimeout(mod.requestFrame, Math.min(wait, LONGEST_TIMER_MS));
    }
  }

  // A frame that throws does not end the loop: it asks for another. Each distinct failure is
  // reported once rather than on every frame.
  const reportedFrameErrors = new Set();
  function frame(ts) {
    frameComes = false;
    if (stopped) return;
    try {
      runFrame(ts);
      rest();
    } catch (err) {
      if (isEngineGone(err)) {
        stop(err);
        return;
      }
      const message = String(err && err.message ? err.message : err);
      if (!reportedFrameErrors.has(message) && reportedFrameErrors.size < 8) {
        reportedFrameErrors.add(message);
        console.error('Frame failed', err);
      }
      // The engine counts a scene it handed out as shown, and hands out nothing more until
      // the scene changes. This one was not shown: it has to come again, with both atlases
      // whole, since an upload may be what failed. (What the plan left undone in the GPU
      // resources the RHI reports itself, with the next plan.)
      try {
        mod._neovaldi_invalidate_presentation();
      } catch (invalidateErr) {
        // The module itself is what failed; the next frame reports it.
      }
      mod.requestFrame();
    }
  }

  function runFrame(ts) {
    const dt = lastTs === 0 ? (1 / 60) : Math.min(0.05, Math.max(0.001, (ts - lastTs) * 0.001));
    lastTs = ts;
    debug.frame();
    // Without a GPU device nothing can be shown. The engine is not stepped either: time
    // resumes where it stopped once the device is back. Wheel distances that arrive meanwhile
    // are dropped: summed until then, they would reach the engine as one long scroll.
    if (!rhi.ready) {
      input.discardWheel();
      return;
    }

    viewport.sync();
    input.flush();
    beforeStep?.();
    const changed = mod._neovaldi_step_frame(dt);
    if (changed) {
      textInput.place();
      const hPtr = mod._neovaldi_get_header_ptr();
      if (hPtr) {
        rhi.renderWasmScene(mod, hPtr);
        const hIdx = hPtr >>> 2;
        appearance.matchWallpaper(hIdx);
        debug.drawn(hIdx);
      }
    } else if (representFrames > 0) {
      representFrames--;
      rhi.presentLastFrame();
    }
    tilt.follow();
    accessibility.sync();
  }

  mod.requestFrame();
}
