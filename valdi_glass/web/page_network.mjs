// HTTP requests and image decoding for the engine: the page's side of the Wasm host's
// PageHttpRequestManager and WasmPlatform::decodeImage.
//
//   connectNetwork(mod);   // before _neovaldi_init
//
// The engine calls Module.httpRequest, httpCancel and decodeImage with an id; the answer goes back
// with the same id, once. The engine bounds neither how many requests it makes at a time nor how
// large an answer is: the browser does the first, MAX_BODY_BYTES the second.

const MAX_BODY_BYTES = 128 * 1024 * 1024;

export function connectNetwork(mod) {
  const underWay = new Map();

  // Calls `use` with each of `parts` (strings and byte arrays) copied into the engine's memory.
  function withCopies(parts, use) {
    const pointers = [];
    try {
      for (const part of parts) {
        const size = typeof part === 'string' ? mod.lengthBytesUTF8(part) + 1 : part.length;
        const pointer = mod._malloc(Math.max(1, size));
        if (!pointer) throw new Error('out of memory');
        pointers.push(pointer);
        if (typeof part === 'string') mod.stringToUTF8(part, pointer, size);
        else mod.HEAPU8.set(part, pointer);
      }
      use(...pointers);
    } finally {
      for (const pointer of pointers) mod._free(pointer);
    }
  }

  mod.httpRequest = async (id, url, method, headerLines, body) => {
    const abort = new AbortController();
    underWay.set(id, abort);
    try {
      const headers = headerLines.split('\n').filter(Boolean).map((line) => {
        const colon = line.indexOf(': ');
        return [line.slice(0, colon), line.slice(colon + 2)];
      });
      const response = await fetch(url, { method, headers, body, signal: abort.signal });
      if (Number(response.headers.get('content-length')) > MAX_BODY_BYTES) throw new Error('the response is too large');
      const bytes = new Uint8Array(await response.arrayBuffer());
      if (bytes.length > MAX_BODY_BYTES) throw new Error('the response is too large');
      const lines = [...response.headers].map(([name, value]) => `${name}: ${value}\n`).join('');
      withCopies([lines, bytes], (linesPointer, bytesPointer) => {
        mod._neovaldi_http_response(id, response.status, linesPointer, bytesPointer, bytes.length);
      });
    } catch (error) {
      // An id that was cancelled is no longer waited for, and this does nothing.
      withCopies([String(error?.message || error)], (message) => mod._neovaldi_http_failure(id, message));
    } finally {
      underWay.delete(id);
    }
  };

  mod.httpCancel = (id) => underWay.get(id)?.abort();

  mod.decodeImage = async (id, bytes, maxSide) => {
    let bitmap = null;
    try {
      // Turned the way its metadata says, which is what `from-image`, the default, does.
      bitmap = await createImageBitmap(new Blob([bytes]));
      const scale = Math.min(1, maxSide / Math.max(bitmap.width, bitmap.height));
      const width = Math.max(1, Math.round(bitmap.width * scale));
      const height = Math.max(1, Math.round(bitmap.height * scale));
      const context = new OffscreenCanvas(width, height).getContext('2d', { willReadFrequently: true, colorSpace: mod.pictureColorSpace ?? 'srgb' });
      context.imageSmoothingQuality = 'high';
      context.drawImage(bitmap, 0, 0, width, height);
      const pixels = context.getImageData(0, 0, width, height).data;
      withCopies([pixels], (pointer) => mod._neovaldi_image_decoded(id, width, height, pointer));
    } catch {
      mod._neovaldi_image_decoded(id, 0, 0, 0);
    } finally {
      bitmap?.close();
    }
  };
}
