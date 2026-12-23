// What the browser shows of the page around the canvas.
//
//   createPageAppearance({ mod, themeColorMeta, topFade }) -> { matchWallpaper(hIdx) }
//     matchWallpaper(hIdx) takes the edge colours from the scene header at `hIdx` (an index into
//     mod.HEAPF32) and, when they changed, restyles the page: the root's background, the
//     theme-color meta and the fade over the top of the canvas. The frame loop calls it for
//     every scene it draws.
import { SceneHeader } from './scene_abi.mjs';

// Where the browser shows the page's own background instead of the canvas (the status
// bar strip in a tab, overscroll), make it continue the wallpaper: the page color and
// theme color are the color of the engine's surface along its top edge, and the page
// background fades from that to the color along its bottom edge. The engine states both
// with every frame it hands out (GlassScene::edge_colors), so nothing is read back from
// the canvas, and the page follows a wallpaper that changes frame by frame.
export function createPageAppearance({ mod, themeColorMeta, topFade }) {
  // In an iOS Safari tab the status bar strip above the page can only be one flat color; the
  // fade is for that strip only.
  topFade.hidden = navigator.standalone !== false;
  let lastEdgeColors = '';
  return {
    matchWallpaper(hIdx) {
      const hf = mod.HEAPF32;
      const rgb = (at) => [0, 1, 2].map((i) => Math.round(hf[hIdx + at + i] * 255)).join(', ');
      const topRgb = rgb(SceneHeader.EDGE_TOP_R);
      const bottomRgb = rgb(SceneHeader.EDGE_BOTTOM_R);
      if (topRgb + bottomRgb === lastEdgeColors) return;
      lastEdgeColors = topRgb + bottomRgb;
      const top = `rgb(${topRgb})`;
      const root = document.documentElement.style;
      root.backgroundColor = top;
      root.backgroundImage = `linear-gradient(${top}, rgb(${bottomRgb}))`;
      document.body.style.background = 'transparent';
      themeColorMeta.setAttribute('content', top);
      topFade.style.backgroundImage = `linear-gradient(rgb(${topRgb}), rgba(${topRgb}, 0))`;
    },
  };
}
