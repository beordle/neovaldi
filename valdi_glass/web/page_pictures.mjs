// The pictures that the page holds for an app, and what is made of pictures, as a service of the page (page_services.mjs).
//
//   const pictures = new Pictures()      drawn from here while the app only has their numbers: those of a video, a camera, or a file
//     hold(source, released) -> number   keeps what a canvas or a texture can be made from; `released` is called when it is given back
//     get(number), size(number), drop(number)
//
//   new PictureWork(pictures)
//     release({ number })
//     hold({ width, height }) -> the picture      the bytes are RGBA in sRGB
//     read({ held, steps }) -> { width, height }   and the same bytes in `content`
//     encode({ type, quality, part, size, … }, call) -> { width, height } and the file in `content`
//         `type` is image/jpeg or image/png. What it is made of is `held` (the number of a picture), `steps` (a drawing of the app's,
//         as page_mesh_renderer.mjs has it), `pixels` ({ width, height, turn, isWide }; the bytes are RGBA, `turn` is how a camera was
//         held as Exif counts it, and `isWide` says Display P3), or else the bytes are those of a file. Only a file is decoded later: all the others are
//         answered at once, which an app that asks for the file of a picture counts on.
//         `part` is what is taken of it, from 0 to 1 of its sides, and `size` how large the longer side becomes at most.

import { paint } from './page_mesh_renderer.mjs';
import { Reply } from './page_services.mjs';

export class Pictures {
  constructor() {
    this._held = new Map();
    this._last = 0;
  }
  hold(source, released = () => {}) {
    this._held.set(++this._last, { source, released });
    return this._last;
  }
  get(number) { return this._held.get(number)?.source; }
  size(number) { return sizeOf(this.get(number)); }
  drop(number) {
    const held = this._held.get(number);
    this._held.delete(number);
    held?.source.close?.();
    held?.released();
  }
}

const sizeOf = (source) => [source?.displayWidth ?? source?.width ?? 0, source?.displayHeight ?? source?.height ?? 0];

/** The two axes of a picture for each way in which Exif says that it lies, for a canvas. */
const TURNS = {
  1: (w, h) => [1, 0, 0, 1, 0, 0], 2: (w, h) => [-1, 0, 0, 1, w, 0], 3: (w, h) => [-1, 0, 0, -1, w, h], 4: (w, h) => [1, 0, 0, -1, 0, h],
  5: (w, h) => [0, 1, 1, 0, 0, 0], 6: (w, h) => [0, 1, -1, 0, h, 0], 7: (w, h) => [0, -1, -1, 0, h, w], 8: (w, h) => [0, -1, 1, 0, 0, w],
};

function canvas(width, height, options) {
  const element = document.createElement('canvas');
  Object.assign(element, { width, height });
  const context = element.getContext('2d', options);
  if (!context) throw new DOMException(`There is no room for a picture of ${width} by ${height}`, 'QuotaExceededError');
  return { element, context };
}

function fromPixels({ width, height, turn = 1, isWide = false }, bytes) {
  const options = { colorSpace: isWide ? 'display-p3' : 'srgb' };
  const flat = canvas(width, height, options);
  flat.context.putImageData(new ImageData(new Uint8ClampedArray(bytes.buffer, bytes.byteOffset, width * height * 4), width, height, options), 0, 0);
  if (turn === 1) return flat.element;
  const turned = turn > 4 ? canvas(height, width, options) : canvas(width, height, options);
  turned.context.setTransform(...TURNS[turn](width, height));
  turned.context.drawImage(flat.element, 0, 0);
  return turned.element;
}

/** The file of a picture, made before this returns. */
function write(source, { type, quality, part = [0, 0, 1, 1], size = Infinity, isWide = false }) {
  const [width, height] = sizeOf(source);
  const [x, y, w, h] = part.map((share, i) => share * (i % 2 ? height : width));
  const scale = Math.min(1, size / Math.max(w, h));
  const { element, context } = canvas(Math.max(1, Math.round(w * scale)), Math.max(1, Math.round(h * scale)), { colorSpace: isWide ? 'display-p3' : 'srgb' });
  if (type === 'image/jpeg') {
    // It has no transparency.
    context.fillStyle = 'white';
    context.fillRect(0, 0, element.width, element.height);
  }
  context.imageSmoothingQuality = 'high';
  context.drawImage(source, x, y, w, h, 0, 0, element.width, element.height);
  const url = element.toDataURL(type, quality);
  if (!url.startsWith(`data:${type};base64,`)) throw new DOMException(`The browser writes no ${type} of this picture`, 'EncodingError');
  return new Reply({ width: element.width, height: element.height }, { content: Uint8Array.from(atob(url.slice(url.indexOf(',') + 1)), (letter) => letter.charCodeAt(0)) });
}

export class PictureWork {
  constructor(pictures) { this._pictures = pictures; }

  release({ number }) { this._pictures.drop(number); }

  _source({ held, steps }) {
    const source = steps ? paint(steps) : this._pictures.get(held);
    if (!source) throw new DOMException('That picture is gone', 'NotFoundError');
    return source;
  }

  hold({ width, height }, { content }) {
    const flat = new OffscreenCanvas(width, height);
    flat.getContext('2d').putImageData(new ImageData(new Uint8ClampedArray(content.buffer, content.byteOffset, width * height * 4), width, height), 0, 0);
    // One that something may shine through.
    return new Reply({}, { picture: this._pictures.hold(flat.transferToImageBitmap()) });
  }

  read(values) {
    const source = this._source(values);
    const [width, height] = sizeOf(source);
    const { context } = canvas(width, height, { willReadFrequently: true });
    context.drawImage(source, 0, 0);
    return new Reply({ width, height }, { content: new Uint8Array(context.getImageData(0, 0, width, height).data.buffer) });
  }

  encode(values, { content }) {
    const { held, steps, pixels } = values;
    if (pixels) return write(fromPixels(pixels, content), { ...values, isWide: pixels.isWide });
    if (!steps && held === undefined) return this._encodeFile(values, content);
    return write(this._source(values), values);
  }

  async _encodeFile(values, content) {
    const bitmap = await createImageBitmap(new Blob([content]));
    try { return write(bitmap, values); } finally { bitmap.close(); }
  }
}
