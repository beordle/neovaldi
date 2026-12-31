// Writes the files of an app into the browser's private file system for its page (page_kept_files.mjs): only a worker may write there at
// once, and in place. One page of an app has its files to write at a time, the first: this worker holds the Web Lock `neovaldi-files:<id>`
// for as long as the page is there. Any other page of the app reads the files as they are when it starts, and changes none.
//
// It is told  { open: { id, tail } }, first;  { change, number };  { take: true } where another page has the files, and wants to have them;
//             { leave: true } once the page writes no more, for one that asked.
// It says     { opened: { rows, packs, sequence, room, isReadOnly } } or { refused: why };  { number, sequence, room, settled } or
//             { number, failed: { name, message } } for a change;  { asked: true } when another page wants the files;  { free: true } when they can be had.

import { FileStore, readContents } from './page_files_store.mjs';

/** All apps of this origin have their files under this folder, each in one of its own. */
const HOMES = 'neovaldi-apps';
/** A page that is just being closed answers no more, but has the lock for a moment. */
const PATIENCE = 3000, GRACE = 400;

let store;
let channel;
let release;

async function folderOf(id) {
  if (!globalThis.navigator?.storage?.getDirectory) throw new DOMException('It has no private file system', 'NotSupportedError');
  const homes = await (await navigator.storage.getDirectory()).getDirectoryHandle(HOMES, { create: true });
  const folder = await homes.getDirectoryHandle(encodeURIComponent(id), { create: true });
  return {
    async names() {
      const names = [];
      for await (const name of folder.keys()) names.push(name);
      return names;
    },
    async open(name) {
      const file = await folder.getFileHandle(name, { create: true });
      if (!file.createSyncAccessHandle) throw new DOMException('It writes no files at once', 'NotSupportedError');
      const handle = await file.createSyncAccessHandle();
      // The first browsers that had them made one wait for this.
      if (typeof handle.getSize() !== 'number') throw new DOMException('It writes no files at once', 'NotSupportedError');
      return handle;
    },
    file: async (name) => (await folder.getFileHandle(name)).getFile(),
    remove: (name) => folder.removeEntry(name),
  };
}

const wait = (ms) => new Promise((later) => { setTimeout(later, ms); });

/** Whether this page has the files to write from now on. */
async function lock(name) {
  if (!navigator.locks) throw new DOMException('It cannot tell the pages of an app apart', 'NotSupportedError');
  const stop = new AbortController();
  const isOurs = new Promise((resolve) => {
    navigator.locks.request(name, { signal: stop.signal }, () => new Promise((leave) => {
      release = leave;
      channel.addEventListener('message', ({ data }) => { if (release && data === 'who') channel.postMessage('here'); });
      resolve(true);
    })).catch(() => resolve(false));
  });
  const isTheirs = new Promise((answer) => { channel.addEventListener('message', ({ data }) => { if (data === 'here') answer(); }); });
  channel.postMessage('who');
  await Promise.race([isOurs, isTheirs, wait(PATIENCE)]);
  if (await Promise.race([isOurs, wait(GRACE)])) return true;
  stop.abort();
  return isOurs;
}

async function room() {
  try {
    const { quota, usage } = await navigator.storage.estimate();
    return quota - usage;
  } catch { return Infinity; }
}

async function open({ id, tail }) {
  const folder = await folderOf(id);
  const name = `neovaldi-files:${id}`;
  channel = new BroadcastChannel(name);
  const isReadOnly = !(await lock(name));
  if (!isReadOnly) store = await FileStore.open(folder, tail);
  channel.addEventListener('message', ({ data }) => {
    if (store && data === 'leave') postMessage({ asked: true });
    if (!store && data === 'left') postMessage({ free: true });
  });
  const { rows, packs } = isReadOnly ? await readContents(folder) : await store.contents();
  postMessage({ opened: { rows, packs, sequence: store?.sequence, room: await room(), isReadOnly } }, packs.flatMap(({ bytes }) => (bytes ? [bytes.buffer] : [])));
}

let written = 0;
async function change(number, asked) {
  try {
    const { settled } = await store.change(asked);
    written += asked.rows.reduce((sum, { ranges = [] }) => sum + ranges.reduce((size, [, bytes]) => size + bytes.length, 0), 0);
    // To ask costs as much as to write.
    const isAsked = written > 1 << 20 || asked.gone.length > 0 || asked.released.length > 0;
    if (isAsked) written = 0;
    postMessage({ number, sequence: store.sequence, settled, room: isAsked ? await room() : undefined });
  } catch (error) {
    postMessage({ number, failed: { name: error.name, message: error.message } });
  }
}

// One after the other.
let last = Promise.resolve();
addEventListener('message', ({ data }) => {
  last = last.then(async () => {
    if (data.open) {
      try { await open(data.open); } catch (error) { postMessage({ refused: `${error.name}: ${error.message}` }); }
    } else if (data.change) await change(data.number, data.change);
    else if (data.take) {
      channel.postMessage('leave');
      setTimeout(() => postMessage({ free: true }), PATIENCE / 2);
    } else if (data.leave) {
      store.close();
      store = undefined;
      release();
      release = undefined;
      channel.postMessage('left');
    }
  }).catch((error) => console.error(`[files] ${error}`));
});
