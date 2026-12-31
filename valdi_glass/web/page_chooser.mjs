// Lets the user choose files of theirs, by the browser's own chooser.
//
//   chooseFiles({ accept, multiple, id, startIn }) -> Promise<File[]>    none if they change their mind. `accept` is as an input has it; `id` and `startIn` as `pickerPlace`
//   pickerPlace({ id, startIn }) -> options    where a chooser begins, for the browsers that let a page say so: in one of the folders that they know by name, or
//                                              where the user last was in one with the same `id`, which may be any text

// Held while the chooser is open: some browsers drop an input that nothing refers to.
let input = null;

export function chooseFiles({ accept = '', multiple = false, id, startIn } = {}) {
  if ((id || startIn) && globalThis.showOpenFilePicker) return pickFiles({ accept, multiple, ...pickerPlace({ id, startIn }) });
  return new Promise((answer, fail) => {
    // The browser opens it only shortly after a touch, and else says nothing at all, not even later.
    if (navigator.userActivation && !navigator.userActivation.isActive) {
      fail(new DOMException('The browser lets the user choose files only when they have just touched the page', 'NotAllowedError'));
      return;
    }
    input = document.createElement('input');
    Object.assign(input, { type: 'file', accept, multiple });
    input.addEventListener('cancel', () => answer([]));
    input.addEventListener('change', () => answer([...input.files]));
    input.click();
  });
}

async function pickFiles({ accept, multiple, ...place }) {
  const endings = accept.split(',').filter((ending) => ending.startsWith('.'));
  const types = endings.length > 0 ? { types: [{ accept: { 'application/octet-stream': endings } }], excludeAcceptAllOption: true } : {};
  try {
    const chosen = await globalThis.showOpenFilePicker({ multiple, ...types, ...place });
    return await Promise.all(chosen.map((handle) => handle.getFile()));
  } catch (error) {
    if (error.name === 'AbortError') return [];
    throw error;
  }
}

export function pickerPlace({ id, startIn }) {
  const place = {};
  if (id) place.id = /^[\w-]{1,32}$/.test(id) ? id : shortName(id);
  if (startIn) place.startIn = startIn;
  return place;
}

/** Of any text a name that a browser takes, the same each time. */
function shortName(text) {
  let hash = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(text)) hash = BigInt.asUintN(64, (hash ^ BigInt(byte)) * 0x100000001b3n);
  return `id-${hash.toString(16)}`;
}
