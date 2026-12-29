// Loads what the page runs: the compositor, the engine's Wasm module and its fonts.
//
//   loadEngine(canvas) -> Promise<{ rhi, mod }>
//     rhi  the compositor (scene_compositor.mjs), drawing to `canvas`
//     mod  the Emscripten module, fonts registered and the emoji rasterizer attached, engine
//          not yet initialised
//   allocCString(mod, str) -> pointer the caller frees with mod._free
//
// The shader and the fonts are fetched from beside this module, as the Wasm module is from
// beside its script: all of one build, wherever the document that started it is.
import { WebGpuDevice } from './rhi_webgpu.mjs';
import { SceneCompositor } from './scene_compositor.mjs';
import { createEmojiRasterizer } from './emoji_raster.mjs';
import { createSystemFontRasterizer } from './system_font_raster.mjs';
import { connectImagePicker } from './page_image_picker.mjs';
import { connectNetwork } from './page_network.mjs';
import createNeoValdiModule from './wasm/neovaldi_wasm_bin.js';

export function allocCString(mod, str) {
  const len = mod.lengthBytesUTF8(str) + 1;
  const ptr = mod._malloc(len);
  mod.stringToUTF8(str, ptr, len);
  return ptr;
}

async function fetchFont(url) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Font fetch failed: ${url} (${res.status})`);
  return new Uint8Array(await res.arrayBuffer());
}

function registerFont(mod, bytes, familyName) {
  const dataPtr = mod._malloc(bytes.byteLength);
  mod.HEAPU8.set(bytes, dataPtr);
  const namePtr = allocCString(mod, familyName);
  mod._neovaldi_register_font(dataPtr, bytes.byteLength, 0, namePtr);
  mod._free(namePtr);
  mod._free(dataPtr);
}

function registerSystemFont(mod, familyName, isTextFont) {
  const name = allocCString(mod, familyName);
  mod._neovaldi_register_web_system_font(name, isTextFont ? 1 : 0);
  mod._free(name);
}

const beside = (path) => new URL(path, import.meta.url).href;

// Apple's systems write in their own font, which a page may use there and nowhere else.
// `?font=system` and `?font=embedded` take one of the two anywhere.
const forcedFont = new URLSearchParams(location.search).get('font');
const WRITES_IN_SYSTEM_FONT = forcedFont ? forcedFont === 'system' : /^(Mac|iP(hone|ad|od))/.test(navigator.platform);

// Registration order is the fallback order, and the first family is the default one.
// Latin / digits / code stay on Inter (HarfBuzz + FreeType); all CJK & CJK punctuation
// and any remaining glyphs fall through to the browser's native system font via Canvas 2D
// (PingFang SC on macOS, Microsoft YaHei on Windows) — saving 3.0 MB and zero missing glyphs.
const FONTS = [
  ...(WRITES_IN_SYSTEM_FONT ? [] : [{ url: beside('./fonts/Inter.ttf'), family: 'Inter' }]),
  // What code and tables of numbers are written in: the family name every platform has one for.
  { url: beside('./fonts/RobotoMono.ttf'), family: 'monospace' },
  { url: beside('./fonts/NotoSymbols.ttf'), family: 'Noto Sans Symbols 2' },
];

// WebGPU where there is one, WebGL 2 otherwise: the same frame plans and the same shader source,
// so the same picture. `?gpu=webgl2` takes the second in any browser. Its code is fetched only
// when it is used.
async function openCompositor(canvas) {
  const forced = new URLSearchParams(location.search).get('gpu');
  let device = forced === 'webgl2' ? null : await WebGpuDevice.open(canvas, beside('./valdi_glass.wgsl'));
  if (!device && forced !== 'webgpu') {
    const { WebGl2Device } = await import('./rhi_webgl2.mjs');
    device = await WebGl2Device.open(canvas);
  }
  if (!device) throw new Error('This browser has neither WebGPU nor a WebGL 2 that draws into half-float textures.');
  return new SceneCompositor(canvas, device);
}

export async function loadEngine(canvas) {
  const [rhi, mod, fontBytes] = await Promise.all([
    openCompositor(canvas),
    createNeoValdiModule(),
    Promise.all(FONTS.map((font) => fetchFont(font.url))),
  ]);
  // `?retain=0` has every frame planned in full; otherwise the compositor keeps its layers
  // between frames. The compositor tells the engine (neovaldi_set_retained_layers).
  rhi.retainedLayers = new URLSearchParams(location.search).get('retain') !== '0';
  // The browser's own fonts, drawn through Canvas 2D: no download, and no character is missing.
  mod.systemFontRaster = createSystemFontRasterizer();
  if (WRITES_IN_SYSTEM_FONT) registerSystemFont(mod, 'System', true);
  FONTS.forEach((font, i) => registerFont(mod, fontBytes[i], font.family));
  registerSystemFont(mod, 'PingFang SC', false);
  // Colour emoji: the browser draws each one once, the engine keeps and draws the picture.
  mod.emojiRaster = createEmojiRasterizer({ colorSpace: () => mod.pictureColorSpace ?? 'srgb' });
  connectNetwork(mod);
  connectImagePicker(mod);
  return { rhi, mod };
}
