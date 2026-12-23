// The page's script: puts the engine on the canvas and connects it to the browser.
//
//   page_viewport.mjs        canvas size, density and safe area; follows the window
//   page_engine.mjs          loads the compositor, the Wasm module and the fonts
//   page_text_input.mjs      the hidden <input> behind the engine's focused text field
//   page_input.mjs           pointer, hover and wheel, held and delivered once per frame; the cursor
//   page_keyboard.mjs        keys for the engine's focus: Tab, Enter, Space, Escape, arrows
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
import { AUTO_LAYOUT, createViewport, followViewport } from './page_viewport.mjs';
import { loadEngine } from './page_engine.mjs';
import { blockPageZoom, createPointerInput } from './page_input.mjs';
import { createTextInput } from './page_text_input.mjs';
import { createKeyboardInput } from './page_keyboard.mjs';
import { createAccessibilityMirror } from './page_accessibility.mjs';
import { createPageAppearance } from './page_appearance.mjs';
import { createDebugPanel, showDebugPanelIfAsked } from './page_debug.mjs';
import { startFrameLoop } from './page_frame_loop.mjs';
import { registerServiceWorker } from './page_service_worker.mjs';

const canvas = document.getElementById('gpu-canvas');
const statusEl = document.getElementById('status');
const telemetryEl = document.getElementById('telemetry');
showDebugPanelIfAsked(telemetryEl);

const viewport = createViewport(canvas, document.getElementById('safe-area-probe'));
viewport.applyToCanvas();
blockPageZoom();

function showFailure(text) {
  statusEl.hidden = false;
  statusEl.style.color = '#fca5a5';
  statusEl.textContent = text;
}

async function boot() {
  try {
    const { rhi, mod } = await loadEngine(canvas);
    window.__neovaldiHooks?.engineLoaded?.({ mod, rhi, SceneHeader });

    viewport.refresh();
    viewport.applyToCanvas();
    const ok = mod._neovaldi_init(viewport.w, viewport.h, viewport.dpr, AUTO_LAYOUT);
    if (!ok) throw new Error('neovaldi_init returned 0');
    statusEl.hidden = true;

    followViewport(mod, viewport);
    const inputEl = document.getElementById('text-input');
    const mirrorRoot = document.getElementById('accessibility');
    const textInput = createTextInput({ mod, inputEl, viewport });
    const input = createPointerInput({ mod, canvas, viewport });
    createKeyboardInput({ mod, inputEl, mirrorRoot });
    const accessibility = createAccessibilityMirror({ mod, root: mirrorRoot, inputEl });
    const appearance = createPageAppearance({
      mod,
      themeColorMeta: document.querySelector('meta[name="theme-color"]'),
      topFade: document.getElementById('top-fade'),
    });
    const debug = createDebugPanel({ mod, rhi, viewport, panel: telemetryEl });
    startFrameLoop({
      mod, rhi, input, textInput, accessibility, appearance, debug,
      // The engine is gone and the canvas keeps its last picture. The page says so, and input
      // no longer reaches the canvas, whose handlers would call the engine.
      onEngineStopped() {
        canvas.style.pointerEvents = 'none';
        showFailure('NeoValdi 已停止运行，请重新加载页面');
      },
    });
  } catch (err) {
    console.error(err);
    showFailure(`启动失败: ${err && err.message ? err.message : err}`);
  }
}

boot();
registerServiceWorker();
