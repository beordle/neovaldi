// Frame statistics, shown when the page is opened with ?debug.
//
//   showDebugPanelIfAsked(panel)
//     shows `panel` if the page was opened with ?debug; needs no engine, so the page calls it
//     before anything is loaded
//   createDebugPanel({ mod, rhi, viewport, panel }) -> { frame(), drawn(hIdx) }
//     frame()      counts a frame the browser asked for
//     drawn(hIdx)  counts a scene handed to the GPU and notes its header's statistics
//     If `panel` is shown it is rewritten twice a second.
import { SceneHeader } from './scene_abi.mjs';

export function showDebugPanelIfAsked(panel) {
  panel.hidden = !new URLSearchParams(location.search).has('debug');
}

export function createDebugPanel({ mod, rhi, viewport, panel }) {
  let frames = 0;
  let gpuDraws = 0;
  let fpsTimer = performance.now();
  let lastBuildMs = 0;
  let lastCounts = { glasses: 0, glyphs: 0 };
  const report = () => {
    const now = performance.now();
    const sec = (now - fpsTimer) * 0.001;
    const rafHz = Math.round(frames / sec);
    const gpuHz = Math.round(gpuDraws / sec);
    panel.textContent =
      `rAF ${rafHz}Hz · GPU ${gpuHz} · Wasm ${lastBuildMs.toFixed(2)}ms · Glass ${lastCounts.glasses} · Glyphs ${lastCounts.glyphs} · Plan ${rhi.lastPlan.steps}/${rhi.lastPlan.captures}\n` +
      `window ${window.innerWidth}×${window.innerHeight} · screen ${screen.width}×${screen.height} · canvas ${viewport.w}×${viewport.h}@${viewport.dpr}\n` +
      `safe ${Object.values(viewport.readSafeArea()).join('/')} · standalone ${navigator.standalone}`;
    frames = 0;
    gpuDraws = 0;
    fpsTimer = now;
  };
  if (!panel.hidden) setInterval(report, 500);
  return {
    frame() {
      frames++;
    },
    drawn(hIdx) {
      gpuDraws++;
      lastBuildMs = mod.HEAPF32[hIdx + SceneHeader.LAST_BUILD_MS];
      lastCounts = {
        glasses: mod.HEAPU32[hIdx + SceneHeader.GLASSES_COUNT],
        glyphs: mod.HEAPU32[hIdx + SceneHeader.SPRITES_COUNT],
      };
    },
  };
}
