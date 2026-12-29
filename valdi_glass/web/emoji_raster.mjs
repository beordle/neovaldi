// Colour emoji for the engine. Its own fonts have none, so the page draws each emoji cluster once
// with the browser's emoji font, on a canvas that is never shown, and hands the pixels over; the
// engine keeps them in its colour atlas and draws them itself from then on (see
// valdi_glass/include/valdi_glass/emoji_sprites.hpp and IHostPlatform::rasterizeEmoji).
//
// The page's whole part is:
//   import { createEmojiRasterizer } from './emoji_raster.mjs';
//   mod.emojiRaster = createEmojiRasterizer();   // before _neovaldi_init
// The Wasm host calls Module.emojiRaster(cluster, pixelSize) synchronously while it lays text out.

// The emoji fonts of the platforms a browser runs on, then whatever the browser falls back to.
export const EMOJI_FONT_FAMILY = "'Apple Color Emoji','Segoe UI Emoji','Noto Color Emoji',sans-serif";

// The engine takes no picture larger than this on a side (kMaxEmojiBitmapSide).
const MAX_SIDE = 512;
// Alpha below this is not ink: what is left of antialiasing where two fills are compared.
const INK_ALPHA = 32;

function makeCanvas(width, height) {
  if (typeof OffscreenCanvas !== 'undefined') return new OffscreenCanvas(width, height);
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  return canvas;
}

// Returns rasterize(cluster, pixelSize): the picture of one emoji cluster at `pixelSize` pixels
// per em, or null when the browser has no colour glyph for it.
//
//   { width, height,   the picture's size in pixels, cropped to its ink
//     data,            Uint8ClampedArray of width * height * 4: RGBA with straight alpha, in the
//                      colour space that colorSpace() names when the first emoji is drawn,
//                      rows top to bottom, which is what getImageData gives and what the
//                      engine's colour atlas holds
//     advance,         how far the pen moves, in pixels (measureText().width)
//     left,            from the pen position to the picture's left edge, in pixels
//     top }            from the baseline up to the picture's top edge, in pixels
//
// Null means "treat it as text": nothing was drawn (no font has it), or it was drawn in the fill
// colour, which is what a missing-glyph box and a text-style glyph (a © from a text font) are.
// A colour glyph ignores the fill, so the cluster is drawn with two fills and compared.
export function createEmojiRasterizer({ fontFamily = EMOJI_FONT_FAMILY, colorSpace = () => 'srgb' } = {}) {
  let canvas = null;
  let ctx = null;

  // One canvas, grown as needed and never shrunk. Resizing a canvas resets its context state.
  function context(width, height) {
    if (!canvas) {
      canvas = makeCanvas(Math.max(width, 128), Math.max(height, 128));
      ctx = canvas.getContext('2d', { willReadFrequently: true, colorSpace: colorSpace() });
    } else if (canvas.width < width || canvas.height < height) {
      canvas.width = Math.max(canvas.width, width);
      canvas.height = Math.max(canvas.height, height);
    }
    return ctx;
  }

  return function rasterize(cluster, pixelSize) {
    if (!cluster || !(pixelSize > 0)) return null;
    const font = `${pixelSize}px ${fontFamily}`;

    let c = context(1, 1);
    if (!c) return null;
    c.font = font;
    const m = c.measureText(cluster);
    const advance = m.width;
    if (!(advance > 0)) return null;

    // Room for the ink wherever the font puts it: the measured box, never less than a generous
    // em box, and a margin for the antialiasing around it.
    const margin = Math.ceil(pixelSize * 0.25) + 2;
    const inkLeft = Math.ceil(Math.max(0, m.actualBoundingBoxLeft || 0));
    const inkRight = Math.ceil(Math.max(advance, m.actualBoundingBoxRight || 0));
    const ascent = Math.ceil(Math.max(pixelSize * 1.1, m.actualBoundingBoxAscent || 0));
    const descent = Math.ceil(Math.max(pixelSize * 0.4, m.actualBoundingBoxDescent || 0));
    const width = inkLeft + inkRight + 2 * margin;
    const height = ascent + descent + 2 * margin;
    if (width > 4 * MAX_SIDE || height > 4 * MAX_SIDE) return null;
    // Whole pixels, so that the glyph is rasterised as it would be in a line of text.
    const originX = margin + inkLeft;
    const baseline = margin + ascent;

    c = context(width, height);
    const draw = (fill) => {
      c.clearRect(0, 0, width, height);
      c.font = font;
      c.textBaseline = 'alphabetic';
      c.textAlign = 'left';
      c.fillStyle = fill;
      c.fillText(cluster, originX, baseline);
      return c.getImageData(0, 0, width, height).data;
    };

    const black = draw('#000');
    // The box of what was drawn.
    let x0 = width, y0 = height, x1 = -1, y1 = -1;
    for (let y = 0; y < height; y++) {
      const row = y * width * 4;
      for (let x = 0; x < width; x++) {
        if (black[row + x * 4 + 3] !== 0) {
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < x0) return null; // No ink: no font draws it.
    const boxW = x1 - x0 + 1;
    const boxH = y1 - y0 + 1;
    if (boxW > MAX_SIDE || boxH > MAX_SIDE) return null;

    // Drawn again in white: where the two differ the glyph took the fill colour. A colour glyph
    // differs nowhere; a box or a text glyph differs everywhere it has ink.
    const white = draw('#fff');
    let ink = 0;
    let tinted = 0;
    for (let y = y0; y <= y1; y++) {
      const row = y * width * 4;
      for (let x = x0; x <= x1; x++) {
        const i = row + x * 4;
        if (black[i + 3] < INK_ALPHA) continue;
        ink++;
        if (Math.abs(black[i] - white[i]) + Math.abs(black[i + 1] - white[i + 1]) +
            Math.abs(black[i + 2] - white[i + 2]) > 96) {
          tinted++;
        }
      }
    }
    if (ink === 0 || tinted * 2 > ink) return null;

    const data = new Uint8ClampedArray(boxW * boxH * 4);
    for (let y = 0; y < boxH; y++) {
      const from = ((y0 + y) * width + x0) * 4;
      data.set(black.subarray(from, from + boxW * 4), y * boxW * 4);
    }
    return { width: boxW, height: boxH, data, advance, left: x0 - originX, top: baseline - y0 };
  };
}
