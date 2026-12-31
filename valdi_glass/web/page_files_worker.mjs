// Writes the files of an app into the browser's private file system for its page (page_kept_files.mjs): only a worker may write there at
// once, and in place. One page of an app has its files to write at a time, the first: this worker holds the Web Lock `neovaldi-files:<id>`
// for as long as the page is there. Any other page of the app reads the files as they are when it starts, and changes none.
//
// It is told  { open: { id } }, first;  { change, number };  { take: true } where another page has the files, and this one is to have them;
//             { measure: true } where there was too little room;  { leave: true } once the page writes no more, for one that asked, or { stays: true } if it cannot let them go.
// It says     { opened: { rows, packs, sequence, covered, room, isReadOnly } }, { keepsNothing: why } for a browser that has no such files, or { refused: why };
//             { number, sequence, room, settled } or { number, failed: { name, message }, room } for a change;  { measured: room };  { asked: true } when another page wants the files;
//             to one that wants them { free: true } when they can be had, and { stays: true } when that takes long;  { left: true } once no page has them.

import { FileStore, readContents } from './page_files_store.mjs';

/** All apps of this origin have their files under this folder, each in one of its own. */
const HOMES = 'neovaldi-apps';
/** A page that is just being closed answers no more, but has the lock for a moment. */
const PATIENCE = 3000, GRACE = 400;
/** A page that takes the files over is loaded again meanwhile. */
const RELOADS = 20000;

let store;
let channel;
let release;
let name;

/** For a browser that has no such files, or not for this page. Anything else that fails is a fault. */
const lacks = (why) => new DOMException(why, 'NotSupportedError');

async function folderOf(id) {
  if (!navigator.storage?.getDirectory) throw lacks('It has no private file system');
  if (!globalThis.FileSystemFileHandle?.prototype.createSyncAccessHandle) throw lacks('It writes no files at once');
  if (!navigator.locks) throw lacks('It cannot tell the pages of an app apart');
  // Some refuse this in a private window.
  const root = await navigator.storage.getDirectory().catch((error) => { throw lacks(`${error.name}: ${error.message}`); });
  let folder;
  // It is made when something is first written: on a full disk not even that can be.
  const find = async (create) => { folder ??= await (await root.getDirectoryHandle(HOMES, { create })).getDirectoryHandle(encodeURIComponent(id), { create }); };
  await find(false).catch((error) => { if (error.name !== 'NotFoundError') throw error; });
  return {
    async names() {
      const names = [];
      if (folder) for await (const name of folder.keys()) names.push(name);
      return names;
    },
    async open(name) {
      await find(true);
      const handle = await (await folder.getFileHandle(name, { create: true })).createSyncAccessHandle();
      // The first browsers that had them made one wait for this.
      if (typeof handle.getSize() !== 'number') throw lacks('It writes no files at once');
      return handle;
    },
    file: async (name) => (await folder.getFileHandle(name)).getFile(),
    remove: (name) => folder.removeEntry(name),
  };
}

const wait = (ms) => new Promise((later) => { setTimeout(later, ms); });

/** Whether this page has the files to write from now on. */
async function lock(name) {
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

/** Another page has the files. Once none has them any more, this one says so: what it knows of them may be old, so it does not go on with them by itself. */
let isTaken = -Infinity;
async function watch(name) {
  for (;;) {
    await navigator.locks.request(name, () => {});
    // That page may only be loaded again, or the one that it gave them to.
    do await wait(PATIENCE); while (performance.now() < isTaken + RELOADS);
    if (!(await navigator.locks.query()).held.some((held) => held.name === name)) break;
  }
  postMessage({ left: true });
}
/** Has them as soon as the other page lets them go, which first keeps all it has. The page is loaded again then, and has them from the start. */
let isWaiting = false, impatience;
function take(name) {
  channel.postMessage('leave');
  clearTimeout(impatience);
  impatience = setTimeout(() => postMessage({ stays: true }), PATIENCE);
  if (isWaiting) return;
  isWaiting = true;
  navigator.locks.request(name, () => {
    clearTimeout(impatience);
    channel.postMessage('taken');
    postMessage({ free: true });
    // For as long as this page is there.
    return new Promise(() => {});
  });
}

async function room() {
  try {
    const { quota, usage } = await navigator.storage.estimate();
    return quota - usage;
  } catch { return Infinity; }
}

async function open({ id }) {
  const folder = await folderOf(id);
  name = `neovaldi-files:${id}`;
  channel = new BroadcastChannel(name);
  const isReadOnly = !(await lock(name));
  if (!isReadOnly) store = await FileStore.open(folder);
  channel.addEventListener('message', ({ data }) => {
    if (store && data === 'leave') postMessage({ asked: true });
    if (data === 'taken') isTaken = performance.now();
    // Another page still has what could not be kept.
    if (isWaiting && data === 'stays') postMessage({ stays: true });
  });
  const { rows, packs } = isReadOnly ? await readContents(folder) : await store.contents();
  postMessage({ opened: { rows, packs, sequence: store?.sequence, covered: store?.covered, room: await room(), isReadOnly } }, packs.flatMap(({ bytes }) => (bytes ? [bytes.buffer] : [])));
  if (isReadOnly) watch(name);
}

let written = 0, isRoomUnknown = false;
async function change(number, asked) {
  try {
    const { settled } = await store.change(asked);
    written += asked.rows.reduce((sum, { ranges = [] }) => sum + ranges.reduce((size, [, bytes]) => size + bytes.length, 0), 0);
    // To ask costs as much as to write.
    const isAsked = isRoomUnknown || written > 1 << 20 || asked.gone.length > 0 || asked.released.length > 0;
    if (isAsked) [written, isRoomUnknown] = [0, false];
    postMessage({ number, sequence: store.sequence, settled, room: isAsked ? await room() : undefined });
  } catch (error) {
    // Until something can be written again, the browser may not say how little there is.
    isRoomUnknown = true;
    postMessage({ number, failed: { name: error.name, message: error.message }, room: await room() });
  }
}

// One after the other.
let last = Promise.resolve();
addEventListener('message', ({ data }) => {
  last = last.then(async () => {
    if (data.open) {
      try { await open(data.open); } catch (error) {
        const why = `${error.name}: ${error.message}`;
        postMessage(error.name === 'NotSupportedError' ? { keepsNothing: why } : { refused: why });
      }
    } else if (data.change) await change(data.number, data.change);
    else if (data.measure) postMessage({ measured: await room() });
    else if (data.take) take(name);
    else if (data.stays) channel.postMessage('stays');
    else if (data.leave) {
      store.close();
      store = undefined;
      release();
      release = undefined;
      watch(name);
    }
  }).catch((error) => console.error(`[files] ${error}`));
});
