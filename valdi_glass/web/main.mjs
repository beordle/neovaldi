// The page's script: puts the engine on the canvas and connects it to the browser.
//
//   start({ showFailure, screen, home, app }) -> Promise
//     resolves once the engine runs, rejects with why it could not start. `showFailure(text, reason)`
//     is how the page says that it has stopped, and why; index.html owns it, and calls start. `screen`
//     names what is shown (Showrooms.ts); the gallery unless given. `app` is the address of a
//     module that builds what is shown itself (page_native_app.mjs), in place of a screen.
//
// Every file is asked for relative to the module that needs it, never to the document: the
// modules, the Wasm module, the shader and the fonts of a staged build all live in that build's
// own directory (see index.html and tools/stage_web_dist.sh).
//
//   page_viewport.mjs        canvas size, density and safe area; follows the window and the motion setting
//   page_engine.mjs          loads the compositor, the Wasm module and the fonts
//   page_text_input.mjs      the hidden <input> behind the engine's focused text field
//   page_input.mjs           pointer, hover and wheel, held and delivered once per frame; the cursor
//   page_tilt.mjs           how the device is held, while something shown goes by it
//   page_keyboard.mjs        keys for the engine's focus: Tab, Enter, Space, Escape, arrows
//   page_network.mjs         HTTP requests and image decoding for the engine
//   page_native_app.mjs      an app that is a Wasm module of its own
//   page_languages.mjs       what that app's Foundation knows of the reader's languages
//   page_image_picker.mjs    the browser's chooser, for an image of the visitor's own
//   page_accessibility.mjs   the engine's accessibility tree as real elements over the canvas
//   page_appearance.mjs      page background, theme color and top fade from the scene's edge colours
//   page_debug.mjs           the ?debug read-out
//   page_frame_loop.mjs      step, draw, recover
//   page_service_worker.mjs  offline launch
//
// A test or measuring harness that has to reach the engine sets, before this script runs (an
// init script, or an inline script above this one):
//
//   window.__neovaldiHooks = { engineLoaded({ mod, rhi, SceneHeader }) { ... } };
//
// engineLoaded is called once, synchronously, when the Wasm module and the compositor exist and
// the fonts are registered, before the engine is initialised and before anything else here
// holds `mod` or `rhi`. It may wrap or replace `mod._neovaldi_*` exports and methods of `rhi`
// (for example its device queue's submit): every module here looks them up at the call, so the
// replacements are what run. The page sets nothing on `window` itself.
import { SceneHeader } from './scene_abi.mjs';
import { AUTO_LAYOUT, createViewport, followDarkMode, followReducedMotion, followViewport } from './page_viewport.mjs';
import { allocCString, loadEngine } from './page_engine.mjs';
import { blockPageZoom, createPointerInput } from './page_input.mjs';
import { createTiltInput } from './page_tilt.mjs';
import { createTextInput } from './page_text_input.mjs';
import { createKeyboardInput } from './page_keyboard.mjs';
import { createAccessibilityMirror } from './page_accessibility.mjs';
import { createPageAppearance } from './page_appearance.mjs';
import { createDebugPanel, showDebugPanelIfAsked } from './page_debug.mjs';
import { startFrameLoop } from './page_frame_loop.mjs';
import { registerServiceWorker } from './page_service_worker.mjs';

// Keeps the address at the screen the app shows (Showroom.tsx), so that a reload or a link comes back to it.
function followPlace(mod, home) {
  mod.placeChanged = (place) => {
    const url = new URL(location.href);
    if (place === home) url.searchParams.delete('screen');
    else url.searchParams.set('screen', place);
    history.replaceState(history.state, '', url);
  };
}

const canvas = document.getElementById('gpu-canvas');
const telemetryEl = document.getElementById('telemetry');
showDebugPanelIfAsked(telemetryEl);

const viewport = createViewport(canvas, document.getElementById('safe-area-probe'));
viewport.applyToCanvas();
blockPageZoom();

async function boot(showFailure, screen, home, app) {
  const { rhi, mod } = await loadEngine(canvas);
  window.__neovaldiHooks?.engineLoaded?.({ mod, rhi, SceneHeader });

  viewport.refresh();
  viewport.applyToCanvas();
  let nativeApp = null;
  if (app) {
    const { loadNativeApp } = await import('./page_native_app.mjs');
    const option = (name) => document.querySelector(`meta[name="neovaldi-${name}"]`).content;
    nativeApp = await loadNativeApp({ mod, rhi }, app, {
      files: option('app-files'), extension: option('app-extension'), id: option('app-id'), languages: option('app-languages'), map: option('map'),
    });
    nativeApp.start(viewport);
  } else {
    followPlace(mod, home);
    const place = allocCString(mod, screen);
    const ok = mod._neovaldi_init(viewport.w, viewport.h, viewport.dpr, AUTO_LAYOUT, place);
    mod._free(place);
    if (!ok) throw new Error('neovaldi_init returned 0');
  }
  document.getElementById('status').hidden = true;

  const viewportFollower = followViewport(mod, viewport);
  followReducedMotion(mod);
  followDarkMode(mod);
  const mirrorRoot = document.getElementById('accessibility');
  const textInput = createTextInput({
    mod,
    inputEl: document.getElementById('text-input'),
    textareaEl: document.getElementById('text-area'),
    keyboard: viewportFollower,
  });
  const input = createPointerInput({ mod, canvas, viewport });
  const tilt = createTiltInput({ mod, canvas });
  createKeyboardInput({ mod, textInput, mirrorRoot });
  const accessibility = createAccessibilityMirror({ mod, root: mirrorRoot, textInput });
  const appearance = createPageAppearance({
    mod,
    themeColorMeta: document.querySelector('meta[name="theme-color"]'),
    topFade: document.getElementById('top-fade'),
  });
  const debug = createDebugPanel({ mod, rhi, viewport, panel: telemetryEl });
  startFrameLoop({
    mod, rhi, viewport: viewportFollower, input, tilt, textInput, accessibility, appearance, debug,
    beforeStep: nativeApp ? () => nativeApp.beforeFrame(viewport) : undefined,
    // The engine is gone and the canvas keeps its last picture. The page says so, and input
    // no longer reaches the canvas, whose handlers would call the engine.
    onEngineStopped(reason) {
      canvas.style.pointerEvents = 'none';
      showFailure(`${document.title} 已停止运行，请重新加载页面`, reason);
    },
  });
}

export async function start({ showFailure, screen, home, app }) {
  registerServiceWorker();
  await boot(showFailure, screen, home, app);
}
