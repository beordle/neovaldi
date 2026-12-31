// Keeps a folder of an app's files (page_files.mjs) in the browser's private file system from one page of the app to the next.
//
//   const kept = await keepFiles(files, { home, id, caches, notify })     once what earlier pages kept is in `home`
//     home, caches    paths of `files`: the folder that is kept, and the one in it that may be emptied when there is little room, before the app starts
//     id              tells this app from others of the same origin
//     notify(what)    the user is to know: 'elsewhere', another page of the app has the files and what is changed here is not kept, or
//                     'full', there was no room for the latest changes; 'failed', they are not kept for another reason; undefined once that is over
//   kept.takeOver()   has the other page give the files up, and loads this one again
//
// What the app changes in one go, until it gives the thread back, is one change of the kept copy, which has all of it or nothing
// (page_files_store.mjs). So a file is there as it was or as it became, however it was written. The changes go to a worker
// (page_files_worker.mjs), one at a time; what comes meanwhile is one change with what else comes. A page that is hidden may be gone at any
// moment, before a worker can write: what is not kept by then stands in `localStorage` too, which a page writes at once, for the next one.
//
// A page reads the content of small files with its start. What is larger is fetched in the middle of the app's call: the private file
// system hands a page only a File, but a request for a Blob may be made to wait. (Memory that is shared with a worker would do as
// well, but a page may not wait for one, and only has any where its server isolates it.)

import { Directory, Errno, Failure, File } from './page_files.mjs';

/** Of `localStorage`, which has room for some five million letters. */
const MOST_AT_ONCE = 4 << 20;
/** With less room than this, or a twentieth of all, the caches are emptied. */
const LITTLE_ROOM = 64 << 20;
/** A browser that does not answer does not keep the app from starting. */
const PATIENCE = 20000;
/** What was not kept is tried again after this long: room may have been made elsewhere. */
const TRIES_AGAIN_AFTER = 30000;

/** Parts of a file: [[from, to]], in their order. */
export class Ranges {
  list = [];
  add(from, to) {
    if (to <= from) return;
    const last = this.list.at(-1);
    // Mostly it goes on where it was.
    if (last && from >= last[0] && from <= last[1]) last[1] = Math.max(last[1], to);
    else if (!last || from > last[1]) this.list.push([from, to]);
    else {
      const apart = this.list.filter(([start, end]) => end < from || start > to);
      const touched = this.list.filter(([start, end]) => end >= from && start <= to);
      this.list = [...apart, [Math.min(from, ...touched.map(([start]) => start)), Math.max(to, ...touched.map(([, end]) => end))]].sort(([a], [b]) => a - b);
    }
    if (this.list.length > 64) this.list = [[this.list[0][0], this.list.at(-1)[1]]];
  }
  with(other) {
    const all = new Ranges();
    for (const [from, to] of [...this.list, ...other.list].sort(([a], [b]) => a - b)) all.add(from, to);
    return all;
  }
  size(end) { return this.list.reduce((sum, [from, to]) => sum + Math.max(0, Math.min(to, end) - from), 0); }
}

/** What is known of a node that is kept: its number, whether nothing of it is, and which parts of it changed since. `sent` is on its way. */
class Kept {
  isNew = true;
  unkept = new Ranges();
  sent;
  constructor(number) { this.number = number; }
  send() {
    this.sent = { isNew: this.isNew, unkept: this.unkept };
    this.isNew = false;
    this.unkept = new Ranges();
  }
  takeBack() {
    if (!this.sent) return;
    this.isNew ||= this.sent.isNew;
    this.unkept = this.unkept.with(this.sent.unkept);
    this.sent = undefined;
  }
  /** With what is on its way as well. */
  get all() { return this.sent ? { isNew: this.isNew || this.sent.isNew, unkept: this.unkept.with(this.sent.unkept) } : this; }
}

/** The content of a file where it is kept, for `File.standOn`. `pieces` are those of its row. */
class KeptContent {
  constructor(pieces, size, packs) {
    Object.assign(this, { pieces, size, packs });
    for (const [pack] of pieces) packs.get(pack).users += 1;
  }
  cut(size) { this.size = size; }
  drop() {
    for (const [pack] of this.pieces) this.packs.leave(pack);
    this.pieces = [];
  }
  /** What of each pack lies between two places of the file, and where. */
  * between(at, length) {
    for (const [pack, from, place, size] of this.pieces) {
      const start = Math.max(at, place), end = Math.min(at + length, place + size);
      if (start < end) yield { source: this.packs.get(pack), from: from + start - place, at: start - at, length: end - start };
    }
  }
  read(at, length) {
    const bytes = new Uint8Array(length);
    for (const part of this.between(at, length)) bytes.set(this.packs.read(part.source, part.from, part.length), part.at);
    return bytes;
  }
  parts(from, to) {
    const parts = [];
    let end = 0;
    for (const { source, from: start, at, length } of this.between(from, to - from)) {
      if (at > end) parts.push(new Uint8Array(at - end));
      parts.push(source.file ? source.file.slice(start, start + length) : source.bytes.subarray(start, start + length));
      end = at + length;
    }
    if (end < to - from) parts.push(new Uint8Array(to - from - end));
    return parts;
  }
}

/** The packs that contents lie in, each with how many files stand on it. */
class Packs extends Map {
  constructor(readFile, isReleased) {
    super();
    this.isReleased = isReleased;
    /** Those of a File that nobody stands on any more: the worker may remove them. */
    this.released = [];
    this.readFile = readFile;
  }
  give({ id, file, bytes }) { this.set(id, { file, bytes, users: 0 }); }
  leave(id) {
    const pack = this.get(id);
    pack.users -= 1;
    if (pack.users > 0) return;
    this.delete(id);
    if (!pack.file) return;
    this.released.push(id);
    this.isReleased();
  }
  read({ file, bytes }, from, length) { return file ? this.readFile(file, from, length) : bytes.subarray(from, from + length); }
}

/** A part of a File, at once. */
export function readFileNow(file, from, length) {
  const url = URL.createObjectURL(file.slice(from, from + length));
  try {
    const request = new XMLHttpRequest();
    request.open('GET', url, false);
    // Each byte as a letter: a request that is waited for may not give bytes.
    request.overrideMimeType('text/plain; charset=x-user-defined');
    request.send();
    const text = request.responseText;
    if (text.length !== length) throw new Error('A part is missing');
    const bytes = new Uint8Array(length);
    for (let i = 0; i < length; i++) bytes[i] = text.charCodeAt(i);
    return bytes;
  } catch (error) {
    throw new Failure(Errno.inputOutput, `(a kept file cannot be read: ${error.message})`);
  } finally { URL.revokeObjectURL(url); }
}

const letters = (bytes) => {
  let text = '';
  for (let at = 0; at < bytes.length; at += 32768) text += String.fromCharCode(...bytes.subarray(at, at + 32768));
  return text;
};

/** A change as text, contents and all, and back. */
export function encodeChange({ after, rows, gone }) {
  const contents = [];
  const plain = rows.map((row) => (row.ranges ? { ...row, ranges: row.ranges.map(([at, bytes]) => { contents.push(letters(bytes)); return [at, bytes.length]; }) } : row));
  return `${JSON.stringify({ after, rows: plain, gone })}\n${contents.join('')}`;
}
export function decodeChange(text) {
  let at = text.indexOf('\n') + 1;
  const change = JSON.parse(text.slice(0, at));
  for (const row of change.rows) {
    row.ranges = row.ranges?.map(([place, length]) => [place, Uint8Array.from({ length }, () => text.charCodeAt(at++))]);
  }
  return change;
}

export class KeptFiles {
  /** Files and folders that are not as they were when it was last looked. */
  #touched = new Set();
  /** What is to be in the next change, and what is in the one that is on its way: { nodes, gone, packs }. */
  #next = { nodes: new Set(), gone: new Set() };
  #sent;
  #lastNumber = 0;
  #change = 0;
  #isAsked = false;
  #hasFailed = false;
  #hasTail = false;
  #isLeaving = false;

  /** `opened` is what the worker began with, `post` tells it something, `tail` is { set(text), remove() } in `localStorage`. */
  constructor(files, { home, caches, notify = () => {}, tail, post, readFile = readFileNow, kept = () => {} }, { rows, packs, sequence, room, isReadOnly }) {
    Object.assign(this, { files, notify, tail, post, onKept: kept, sequence, room, isReadOnly });
    this.packs = new Packs(readFile, () => this.#ask());
    this.home = files.makeDirectory(home);
    this.#restore(rows, packs);
    files.keeper = this;
    this.changed(this.home);
    this.caches = files.makeDirectory(caches);
  }

  #restore(rows, packs) {
    for (const pack of packs) this.packs.give(pack);
    const nodes = new Map([[0, this.home]]);
    for (const row of rows) if (row.k !== 0) nodes.set(row.k, row.s === undefined ? new Directory() : new File());
    for (const { k, p, n, m, s, c } of rows) {
      const node = nodes.get(k);
      if (k !== 0) this.files.link(nodes.get(p), n, node);
      if (s !== undefined) {
        node.size = s;
        if (c.length > 0) node.standOn(new KeptContent(c, s, this.packs));
      }
      node.kept = new Kept(k);
      node.kept.isNew = false;
      this.#lastNumber = Math.max(this.#lastNumber, k);
    }
    // Last: to put something into a folder is to change it.
    for (const { k, m } of rows) nodes.get(k).modified = m;
  }

  // What the tree asks and tells.

  changed(node) {
    if (this.isReadOnly) return;
    this.#touched.add(node);
    this.#ask();
  }
  #ask() {
    if (this.#isAsked || this.isReadOnly) return;
    this.#isAsked = true;
    // When the app has given the thread back.
    queueMicrotask(() => {
      this.#isAsked = false;
      this.#hand();
    });
  }
  #isIn(node, folder) {
    for (let at = node; at; at = at.parent) if (at === folder) return true;
    return false;
  }
  refusal(node, size) {
    if (!this.isReadOnly && size === 0) return Errno.ok;
    if (!this.#isIn(node, this.home)) return Errno.ok;
    // Those are nothing to lose.
    if (this.isReadOnly) return this.#isIn(node, this.caches) ? Errno.ok : Errno.readOnly;
    if (size + this.#unkeptSize(node) <= this.room) return Errno.ok;
    return Errno.noSpace;
  }
  /** What is to be written of others is mostly nothing by the time that a file is so large that it matters. */
  #unkeptSize(node) { return node.kept ? node.kept.all.unkept.size(node.size) : node.size ?? 0; }

  // What has a place in the folder has a number, and what has none any more is gone.
  #settle() {
    const { nodes, gone } = this.#next;
    const number = (node) => {
      if (!node.kept) node.kept = new Kept(node === this.home ? 0 : ++this.#lastNumber);
      nodes.add(node);
    };
    const enter = (node) => {
      const isKnown = node.kept !== undefined;
      number(node);
      // With all that came along with it.
      if (!isKnown && node instanceof Directory) node.entries.forEach(enter);
    };
    const leave = (node) => {
      if (!node.kept) return;
      gone.add(node.kept.number);
      nodes.delete(node);
      node.kept = undefined;
      if (node instanceof Directory) node.entries.forEach(leave);
    };
    for (const node of this.#touched) if (this.#isIn(node, this.home)) enter(node); else leave(node);
    this.#touched.clear();
  }
  #describe(nodes, withSent) {
    return [...nodes].filter((node) => node.kept).map((node) => {
      const { number, all } = node.kept;
      const { isNew, unkept } = withSent ? all : node.kept;
      const row = { k: number, p: node.parent === undefined || node === this.home ? undefined : node.parent.kept.number, n: node.name, m: node.modified };
      if (node instanceof Directory) return row;
      Object.assign(row, { s: node.size, isNew });
      const parts = isNew ? [[0, node.size]] : unkept.list.map(([from, to]) => [from, Math.min(to, node.size)]);
      // In parts that the machine has room for.
      row.ranges = parts.flatMap(([from, to]) => {
        const pieces = [];
        for (let at = from; at < to; at += 1 << 20) pieces.push([at, node.slice(at, Math.min(to, at + (1 << 20)))]);
        return pieces;
      });
      return row;
    });
  }

  /** Hands on what has changed, unless something is on its way: then with what else comes until that is there. */
  #hand() {
    if (this.isReadOnly) return;
    this.#settle();
    const { nodes, gone } = this.#next;
    if (!this.#sent && (nodes.size > 0 || gone.size > 0 || this.packs.released.length > 0)) {
      let rows;
      try { rows = this.#describe(nodes, false); } catch (error) {
        // Something of it cannot be read. The next change may be without it.
        console.error(`[files] ${error.message}`);
        return;
      }
      const isUsers = [...nodes].some((node) => node instanceof File && !this.#isIn(node, this.caches) && !node.name.endsWith('.plist'));
      const released = this.packs.released.splice(0);
      this.#sent = { nodes, gone, released, isUsers, size: rows.reduce((sum, { ranges = [] }) => sum + ranges.reduce((all, [, bytes]) => all + bytes.length, 0), 0) };
      this.#next = { nodes: new Set(), gone: new Set() };
      for (const node of nodes) node.kept.send();
      this.post({ number: ++this.#change, change: { rows, gone: [...gone], released } }, rows.flatMap(({ ranges = [] }) => ranges.map(([, bytes]) => bytes.buffer)));
    }
    if (globalThis.document?.hidden) this.leaveTail();
  }

  /** What the worker says of a change. */
  answer({ sequence, room, settled, failed }) {
    const { nodes, gone, released, isUsers, size } = this.#sent;
    this.#sent = undefined;
    if (failed) {
      for (const node of nodes) if (node.kept) { node.kept.takeBack(); this.#next.nodes.add(node); }
      for (const number of gone) this.#next.gone.add(number);
      this.packs.released.push(...released);
      const isFull = failed.name === 'QuotaExceededError';
      console.error(`[files] The latest changes are not kept: ${failed.message || failed.name}`);
      // Nothing more is taken until something is removed: that is the next change.
      if (isFull) this.room = 0;
      this.#hasFailed = true;
      this.notify(isFull ? 'full' : 'failed');
      clearTimeout(this.again);
      this.again = setTimeout(() => this.#ask(), TRIES_AGAIN_AFTER);
      this.again.unref?.();
      if (this.#isLeaving) this.#leave();
      return;
    }
    this.sequence = sequence;
    this.room = room ?? this.room - size;
    for (const node of nodes) if (node.kept) node.kept.sent = undefined;
    const files = new Map([...nodes].filter((node) => node.kept).map((node) => [node.kept.number, node]));
    for (const { k, pack, file } of settled) {
      const node = files.get(k);
      if (!node || node.kept.unkept.list.length > 0 || this.#touched.has(node) || this.#next.nodes.has(node)) this.packs.released.push(pack);
      else {
        this.packs.give({ id: pack, file });
        node.standOn(new KeptContent([[pack, 0, 0, node.size]], node.size, this.packs));
      }
    }
    if (this.#hasTail) {
      this.tail.remove();
      this.#hasTail = false;
    }
    if (this.#hasFailed) {
      this.#hasFailed = false;
      this.notify(undefined);
    }
    if (isUsers) this.onKept();
    this.#hand();
    if (this.#isLeaving && !this.#sent) this.#leave();
  }

  get isKept() { return this.isReadOnly || !(this.#sent || this.#touched.size > 0 || this.#next.nodes.size > 0 || this.#next.gone.size > 0); }

  /** The page may be gone at any moment. Whether nothing is lost then. */
  leaveTail() {
    if (this.isKept) return true;
    this.#settle();
    const nodes = new Set([...this.#sent?.nodes ?? [], ...this.#next.nodes]);
    const size = [...nodes].reduce((sum, node) => sum + (node.kept && node instanceof File ? (node.kept.all.isNew ? node.size : node.kept.all.unkept.size(node.size)) : 0), 0);
    if (size <= MOST_AT_ONCE) {
      try {
        this.tail.set(encodeChange({ after: this.sequence, rows: this.#describe(nodes, true), gone: [...this.#sent?.gone ?? [], ...this.#next.gone] }));
        this.#hasTail = true;
        return true;
      } catch { /* No room there either. */ }
    }
    // An older one is not to be taken for all there was.
    this.tail.remove();
    return false;
  }

  /** Another page wants the files: it has them once all is kept. */
  giveUp() {
    this.#isLeaving = true;
    this.#hand();
    if (!this.#sent) this.#leave();
  }
  #leave() {
    this.#isLeaving = false;
    this.isReadOnly = true;
    this.post({ leave: true });
    this.notify('elsewhere');
  }
}

export async function keepFiles(files, { home, id, caches, notify }) {
  const key = `neovaldi-files:${id}`;
  const text = (use) => { try { return use(localStorage); } catch { return undefined; } };
  const tail = { set: (value) => localStorage.setItem(key, value), remove: () => text((storage) => storage.removeItem(key)) };
  let worker;
  let kept;
  let opened;
  try {
    worker = new Worker(new URL('./page_files_worker.mjs', import.meta.url), { type: 'module' });
    opened = await new Promise((resolve, reject) => {
      setTimeout(() => reject(new Error('It does not answer')), PATIENCE);
      worker.onerror = (event) => reject(new Error(event.message || 'Its worker does not start'));
      worker.onmessage = ({ data }) => {
        if (data.opened) resolve(data.opened);
        else if (data.refused) reject(new Error(data.refused));
        else if (data.asked) kept.giveUp();
        else if (data.free) location.reload();
        else if (data.number !== undefined) kept.answer(data);
      };
      const left = text((storage) => storage.getItem(key));
      let before;
      try { before = left ? decodeChange(left) : undefined; } catch { /* Not whole. */ }
      worker.postMessage({ open: { id, tail: before } });
    });
    // Where a request may not wait, all of it is in memory.
    const { file } = opened.packs.find((pack) => pack.file) ?? {};
    try { if (file) readFileNow(file, 0, 1); } catch {
      await Promise.all(opened.packs.map(async (pack) => {
        pack.bytes ??= new Uint8Array(await pack.file.arrayBuffer());
        pack.file = undefined;
      }));
    }
  } catch (error) {
    worker?.terminate();
    console.warn(`[files] This browser keeps no files of the app: they are gone when the page is closed (${error.message})`);
    for (const path of [home, caches]) files.makeDirectory(path);
    return undefined;
  }
  if (!opened.isReadOnly) tail.remove();
  const isFull = `${key}:full`;
  const tell = (what) => {
    if (what === 'full') text((storage) => storage.setItem(isFull, 'yes'));
    notify?.(what);
  };
  kept = new KeptFiles(files, { home, caches, notify: tell, tail, post: (message, given = []) => worker.postMessage(message, given), kept: askToKeep }, opened);
  // Before the app starts, as a device does: never while it runs.
  if (!opened.isReadOnly && (text((storage) => storage.getItem(isFull)) || await hasLittleRoom(opened.room))) {
    text((storage) => storage.removeItem(isFull));
    files.empty(caches);
  }
  worker.onerror = (event) => {
    console.error(`[files] ${event.message}`);
    tell('failed');
  };
  kept.takeOver = () => worker.postMessage({ take: true });
  if (opened.isReadOnly) tell('elsewhere');

  const leaves = () => { if (document.hidden) kept.leaveTail(); };
  document.addEventListener('visibilitychange', leaves);
  window.addEventListener('pagehide', () => {
    // The next page has the files at once then, and need not wait until this worker is gone.
    if (kept.leaveTail()) worker.terminate();
  });
  // It was put away, and its worker with it.
  window.addEventListener('pageshow', (event) => { if (event.persisted) location.reload(); });
  window.addEventListener('beforeunload', (event) => { if (!kept.leaveTail()) event.preventDefault(); });
  return kept;
}

async function hasLittleRoom(room) {
  if (room >= LITTLE_ROOM) return false;
  try { return room < (await navigator.storage.estimate()).quota / 20; } catch { return false; }
}

/** The browser may otherwise throw away what a site keeps when the disk is full. Some ask the user, so this waits until the app has kept something of
 *  theirs and they have used it; and it asks once, and again when they have installed the app. */
async function askToKeep() {
  try {
    if (!navigator.storage.persist || !navigator.userActivation?.hasBeenActive || await navigator.storage.persisted()) return;
    const how = matchMedia('(display-mode: browser)').matches ? 'page' : 'app';
    if (localStorage.getItem('neovaldi-files-asked') === how) return;
    localStorage.setItem('neovaldi-files-asked', how);
    await navigator.storage.persist();
  } catch { /* Then it is as the browser has it. */ }
}
