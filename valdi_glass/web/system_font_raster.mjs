// System font glyph measurer and R8 alpha rasterizer for NeoValdi Web (WASM).
//
// On Apple's systems text is written in their own font. Elsewhere Latin / digits / code stay on the
// embedded HarfBuzz + FreeType typeface for exact kerning;
// all CJK ideographs, CJK punctuation, and any other glyphs missing from the small embedded
// fonts fall back to this Canvas 2D rasterizer, which borrows the OS's native CJK font
// (PingFang SC on macOS/iOS, Microsoft YaHei on Windows, Noto Sans CJK on Linux/Android)
// with zero extra font download and zero missing characters.

export const SYSTEM_CJK_FONT_FAMILY =
  "'PingFang SC','Hiragino Sans GB','Microsoft YaHei','Noto Sans CJK SC',-apple-system,BlinkMacSystemFont,sans-serif";

export const SYSTEM_TEXT_FONT_FAMILY = '-apple-system,BlinkMacSystemFont,system-ui,sans-serif';
// Where the characters end that the font for text draws, as in skia_shim.cpp.
const TEXT_END = 0x2190;

const MAX_GLYPH_SIDE = 512;

function makeCanvas(width, height) {
  if (typeof OffscreenCanvas !== 'undefined') return new OffscreenCanvas(width, height);
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  return canvas;
}

export function createSystemFontRasterizer({ fontFamily = SYSTEM_CJK_FONT_FAMILY, textFontFamily = SYSTEM_TEXT_FONT_FAMILY } = {}) {
  let canvas = null;
  let ctx = null;

  function context(width, height) {
    if (!canvas) {
      canvas = makeCanvas(Math.max(width, 128), Math.max(height, 128));
      ctx = canvas.getContext('2d', { willReadFrequently: true });
    } else if (canvas.width < width || canvas.height < height) {
      canvas.width = Math.max(canvas.width, width);
      canvas.height = Math.max(canvas.height, height);
    }
    return ctx;
  }

  function fontSpec(codepoint, pixelSize, weight) {
    const w = weight >= 700 ? 700 : weight >= 600 ? 600 : weight >= 500 ? 500 : 400;
    return `${w} ${pixelSize}px ${codepoint < TEXT_END ? textFontFamily : fontFamily}`;
  }

  function measure(codepoint, pixelSize, weight) {
    if (!(codepoint > 0) || !(pixelSize > 0)) return 0;
    const c = context(1, 1);
    if (!c) return pixelSize;
    c.font = fontSpec(codepoint, pixelSize, weight);
    const ch = String.fromCodePoint(codepoint);
    const adv = c.measureText(ch).width;
    return Number.isFinite(adv) && adv > 0 ? adv : pixelSize;
  }

  // The glyph moved `subpixelX` of a pixel to the right.
  function rasterize(codepoint, pixelSize, weight, subpixelX = 0) {
    if (!(codepoint > 0) || !(pixelSize > 0.5)) return null;
    const ch = String.fromCodePoint(codepoint);
    const font = fontSpec(codepoint, pixelSize, weight);

    let c = context(1, 1);
    if (!c) return null;
    c.font = font;
    const m = c.measureText(ch);
    const advance = Number.isFinite(m.width) && m.width > 0 ? m.width : pixelSize;

    const margin = Math.ceil(pixelSize * 0.25) + 2;
    const inkLeft = Math.ceil(Math.max(0, m.actualBoundingBoxLeft || 0));
    const inkRight = Math.ceil(Math.max(advance, m.actualBoundingBoxRight || 0) + subpixelX);
    const ascent = Math.ceil(Math.max(pixelSize * 1.05, m.actualBoundingBoxAscent || 0));
    const descent = Math.ceil(Math.max(pixelSize * 0.35, m.actualBoundingBoxDescent || 0));
    const width = inkLeft + inkRight + 2 * margin;
    const height = ascent + descent + 2 * margin;
    if (width <= 0 || height <= 0 || width > 4 * MAX_GLYPH_SIDE || height > 4 * MAX_GLYPH_SIDE) {
      return null;
    }

    const originX = margin + inkLeft;
    const baseline = margin + ascent;

    c = context(width, height);
    c.clearRect(0, 0, width, height);
    c.font = font;
    c.textBaseline = 'alphabetic';
    c.textAlign = 'left';
    c.fillStyle = '#ffffff';
    c.fillText(ch, originX + subpixelX, baseline);

    const rgba = c.getImageData(0, 0, width, height).data;
    let x0 = width, y0 = height, x1 = -1, y1 = -1;
    for (let y = 0; y < height; y++) {
      const row = y * width * 4;
      for (let x = 0; x < width; x++) {
        if (rgba[row + x * 4 + 3] !== 0) {
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < x0) {
      return { width: 0, height: 0, bearingX: 0, bearingY: 0, alpha: null };
    }
    const boxW = x1 - x0 + 1;
    const boxH = y1 - y0 + 1;
    if (boxW > MAX_GLYPH_SIDE || boxH > MAX_GLYPH_SIDE) return null;

    const alpha = new Uint8Array(boxW * boxH);
    for (let y = 0; y < boxH; y++) {
      const srcRow = (y0 + y) * width * 4;
      const dstRow = y * boxW;
      for (let x = 0; x < boxW; x++) {
        alpha[dstRow + x] = rgba[srcRow + (x0 + x) * 4 + 3];
      }
    }
    return {
      width: boxW,
      height: boxH,
      bearingX: x0 - originX,
      bearingY: baseline - y0,
      alpha,
    };
  }

  return { measure, rasterize };
}
