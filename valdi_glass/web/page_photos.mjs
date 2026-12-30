// The user's photos and videos, as far as they give them to the app, as a service of the page (page_services.mjs).
//
//   choose({ images, videos, multiple, isCompatible }) -> [{ number, name, type, size, modified, converts }]
//        none if they change their mind. `isCompatible` asks for pictures that every app reads: `converts` says of one that is
//        not whether a JPEG can be made of it
//   load({ number, type }, call) -> { path }   writes one where the app reads its files, as it is or, with another `type`, converted;
//        tells { done } on the way, from 0 to 1
//   preview({ number, side }) -> { width, height } of the whole, and a picture whose shorter side has so many pixels
//   release({ number })

import { chooseFiles } from './page_chooser.mjs';
import { Reply } from './page_services.mjs';

/** What browsers do not name the type of. */
const TYPES = { heic: 'image/heic', heif: 'image/heif', avif: 'image/avif', webp: 'image/webp', tif: 'image/tiff', tiff: 'image/tiff',
  mov: 'video/quicktime', mkv: 'video/x-matroska', m4v: 'video/mp4', avi: 'video/x-msvideo' };
/** Those that every app reads. */
const COMMON = /^image\/(jpeg|png|gif)$/;

const typeOf = (file) => file.type || (TYPES[file.name.split('.').pop().toLowerCase()] ?? '');

async function decode(file) {
  if (typeOf(file) !== 'image/svg+xml') return createImageBitmap(file);
  const element = new Image();
  element.src = URL.createObjectURL(file);
  try {
    await element.decode();
    return element;
  } finally { URL.revokeObjectURL(element.src); }
}

/** An early picture of a video. */
async function firstPicture(file) {
  const video = document.createElement('video');
  Object.assign(video, { muted: true, playsInline: true, preload: 'auto', src: URL.createObjectURL(file) });
  try {
    await new Promise((ready, fail) => {
      video.onerror = () => fail(new DOMException(video.error?.message || 'The browser does not play this video', 'NotSupportedError'));
      video.onseeked = ready;
      // The very first is black in many.
      video.onloadeddata = () => { video.currentTime = Math.min(0.1, (video.duration || 0) / 2); };
    });
    return await createImageBitmap(video);
  } finally {
    URL.revokeObjectURL(video.src);
    video.removeAttribute('src');
    video.load();
  }
}

export class Photos {
  constructor(files, pictures) {
    this._files = files;
    this._pictures = pictures;
    this._given = new Map();
    this._last = 0;
  }

  async choose({ images, videos, multiple, isCompatible }) {
    const kinds = [images && 'image/', videos && 'video/'].filter(Boolean);
    const chosen = await chooseFiles({ accept: kinds.map((kind) => `${kind}*`).join(','), multiple });
    // A chooser may let the user have all files listed after all.
    const wanted = chosen.filter((file) => kinds.some((kind) => typeOf(file).startsWith(kind)));
    return Promise.all(wanted.map(async (file) => {
      const type = typeOf(file);
      let converts = false;
      if (isCompatible && type.startsWith('image/') && !COMMON.test(type)) {
        try {
          (await decode(file)).close?.();
          converts = true;
        } catch { /* It stays what it is. */ }
      }
      this._given.set(++this._last, file);
      return { number: this._last, name: file.name, type, size: file.size, modified: file.lastModified, converts };
    }));
  }

  _file(number) {
    const file = this._given.get(number);
    if (!file) throw new DOMException('That file was given back', 'NotFoundError');
    return file;
  }

  async load({ number, type }, call) {
    const file = this._file(number);
    let content;
    let { name } = file;
    if (type && type !== typeOf(file)) {
      const source = await decode(file);
      const canvas = new OffscreenCanvas(source.width, source.height);
      canvas.getContext('2d').drawImage(source, 0, 0);
      source.close?.();
      content = new Uint8Array(await (await canvas.convertToBlob({ type, quality: 0.9 })).arrayBuffer());
      // Nobody would know of the file to take it away.
      if (call.signal.aborted) return undefined;
      name = `${name.replace(/\.[^.]*$/, '')}.${type === 'image/jpeg' ? 'jpeg' : type.split('/')[1]}`;
    } else {
      content = new Uint8Array(file.size);
      let done = 0;
      for (const reader = file.stream().getReader(); ;) {
        const part = await reader.read();
        if (call.signal.aborted) {
          reader.cancel();
          return undefined;
        }
        if (part.done) break;
        content.set(part.value, done);
        done += part.value.length;
        call.tell({ done: done / file.size });
      }
    }
    const path = `/tmp/photos/${number}-${++this._last}/${name.replaceAll('/', '-')}`;
    this._files.write(path, content);
    return { path };
  }

  async preview({ number, side }) {
    const file = this._file(number);
    const source = await (typeOf(file).startsWith('video/') ? firstPicture(file) : decode(file));
    const { width, height } = source;
    const scale = Math.min(1, side / Math.min(width, height));
    const canvas = new OffscreenCanvas(Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale)));
    const context = canvas.getContext('2d');
    context.imageSmoothingQuality = 'high';
    context.drawImage(source, 0, 0, canvas.width, canvas.height);
    source.close?.();
    return new Reply({ width, height }, { picture: this._pictures.hold(canvas.transferToImageBitmap()) });
  }

  release({ number }) { this._given.delete(number); }
}
