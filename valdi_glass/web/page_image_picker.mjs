// Lets the person choose an image: the page's side of WasmPlatform::pickImage.
//
//   connectImagePicker(mod);   // before _neovaldi_init
//
// The engine calls Module.pickImage with an id, while the tap that asked for it still counts as
// the person's: the browser opens its own chooser for nothing else. The answer goes back with the
// same id: a data: URL, or an empty string when nothing was chosen. The image stays on this device.

/** The most pixels each way of what the engine is handed: sharp across a phone, and no more to hold. */
const MAX_SIDE = 1024;

async function shrunk(file) {
  // Turned the way its metadata says, which is what `from-image`, the default, does.
  const bitmap = await createImageBitmap(file);
  try {
    const scale = Math.min(1, MAX_SIDE / Math.max(bitmap.width, bitmap.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(bitmap.width * scale));
    canvas.height = Math.max(1, Math.round(bitmap.height * scale));
    const context = canvas.getContext('2d');
    context.imageSmoothingQuality = 'high';
    context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    // PNG keeps what is transparent so, which then counts for no colour.
    return canvas.toDataURL('image/png');
  } finally {
    bitmap.close();
  }
}

export function connectImagePicker(mod) {
  // Held while the chooser is open: some browsers drop an input that nothing refers to.
  let input = null;

  mod.pickImage = (id) => {
    const answer = (url) => {
      const size = mod.lengthBytesUTF8(url) + 1;
      const at = mod._malloc(size);
      mod.stringToUTF8(url, at, size);
      mod._neovaldi_image_picked(id, at);
      mod._free(at);
    };
    input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/*';
    input.addEventListener('cancel', () => answer(''));
    input.addEventListener('change', async (event) => {
      const file = event.target.files[0];
      // An image the browser cannot read is handed on as one the engine cannot either, so that the
      // app says so instead of taking it for a change of mind.
      answer(file ? await shrunk(file).catch(() => 'data:image/png;base64,') : '');
    });
    input.click();
  };
}
