// Keeps a folder of an app's files (page_files.mjs) in the browser's private file system from one page of the app to the next.
//
//   const kept = await keepFiles(files, { home, id, caches, notify })     once what earlier pages kept is in `home`
//     home, caches    paths of `files`: the folder that is kept, and the one in it that may be emptied when there is little room, before the app starts
//     id              tells this app from others of the same origin
//     notify(what)    the user is to know: 'elsewhere', another page of the app has the files and what is changed here is not kept; 'left', that page has
//                     gone, and this one can have them once it is loaded again; 'full', there was no room for the latest changes; 'failed', they are not
//                     kept for another reason; 'unopened', nothing of the files can be read or kept; undefined once that is over. Each is said once
//   kept.takeOver()   has the other page give the files up, and loads this one again
//
// What the app changes in one go, until it gives the thread back, is one change of the kept copy, which has all of it or nothing
// (page_files_store.mjs). So a file is there as it was or as it became, however it was written. The changes go to a worker
// (page_files_worker.mjs), one at a time; what comes meanwhile is one change with what else comes. A page that is hidden may be gone at any
// moment, before a worker can write: what is not kept by then stands in `localStorage` too, which a page writes at once. The next one goes on
// with it as if it had made the changes itself, also where there is still no room for them.
//
// Without a private file system the app runs in memory, and `keepFiles` gives undefined. Where there is one that fails, the files may well be
// there: then the folder only reads, as in a page that does not have the files, and the user is told.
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
/** What a file or folder takes besides its content, about. */
const ROW = 200;
const MOST_RANGES = 1024;

/** Parts of a file: [[from, to]], in their order. Of very many, those that are nearest to each other become one. */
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
    if (this.list.length > MOST_RANGES) this.#join();
  }
  /** Half of them, for this not to be done each time. */
  #join() {
    const gaps = this.list.slice(1).map(([from], index) => from - this.list[index][1]).sort((a, b) => a - b);
    const widest = gaps[gaps.length >> 1];
    const joined = [this.list[0]];
    for (const range of this.list.slice(1)) {
      if (range[0] - joined.at(-1)[1] <= widest) joined.at(-1)[1] = range[1]; else joined.push(range);
    }
    this.list = joined;
  }
  /** How much between two places is in none of them. */
  missing(from, to) { return this.list.reduce((left, [start, end]) => left - Math.max(0, Math.min(end, to) - Math.max(start, from)), Math.max(0, to - from)); }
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

/** What is to be written of a node with the next change. */
const bytesOf = (node) => (node instanceof Directory ? 0 : !node.kept || node.kept.isNew ? node.size : node.kept.unkept.size(node.size));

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
  /** The packs stay for as long, whatever becomes of the file. */
  hold() {
    let held = this.pieces.map(([pack]) => pack);
    for (const pack of held) this.packs.get(pack).users += 1;
    return () => {
      for (const pack of held) this.packs.leave(pack);
      held = [];
    };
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
export function encodeChange({ id, after, rows, gone }) {
  const contents = [];
  const plain = rows.map((row) => (row.ranges ? { ...row, ranges: row.ranges.map(([at, bytes]) => { contents.push(letters(bytes)); return [at, bytes.length]; }) } : row));
  return `${JSON.stringify({ id, after, rows: plain, gone })}\n${contents.join('')}`;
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
  /** What the next change takes of the room: the bytes of each node in it, and all of them. */
  #takes = new Map();
  #taken = 0;
  /** Files that could not be read when they were to be written. */
  #unread = new Set();
  #lastNumber = 0;
  #change = 0;
  #isAsked = false;
  /** What the user was last told. They are told of it once, not each time that it is tried again. */
  #trouble;
  #isMeasuring = false;
  /** The name of what is put away in `localStorage`. */
  #tail;
  #isLeaving = false;

  /** `opened` is what the worker began with, `post` tells it something, `tail` is { get() -> text, set(text), remove() } in `localStorage`. Without `mayWait`
   *  no File can be read at once. `emptiesCaches` is for a page with little room, before the app starts. */
  constructor(files, { home, caches, notify = () => {}, tail, post, readFile = readFileNow, kept = () => {}, mayWait = true, emptiesCaches = false },
    { rows, packs, sequence, covered, room, isReadOnly }) {
    Object.assign(this, { files, notify, tail, post, mayWait, onKept: kept, sequence, room, isReadOnly });
    this.packs = new Packs(readFile, () => this.#ask());
    this.home = files.makeDirectory(home);
    const nodes = this.#restore(rows, packs);
    files.keeper = this;
    this.changed(this.home);
    if (!isReadOnly) this.#resume(nodes, covered);
    this.#dropLost(nodes);
    this.caches = files.makeDirectory(caches);
    if (emptiesCaches && !isReadOnly) this.#emptyCaches();
  }

  #restore(rows, packs) {
    for (const pack of packs) this.packs.give(pack);
    const nodes = new Map([[0, this.home]]);
    for (const row of rows) if (row.k !== 0) nodes.set(row.k, row.s === undefined ? new Directory() : new File());
    for (const { k, p, n, s, c } of rows) {
      const node = nodes.get(k);
      if (k !== 0 && nodes.has(p)) this.files.link(nodes.get(p), n, node);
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
    return nodes;
  }

  /** The page before put away what it could not hand on. This one goes on from there, as if it had done that itself: it is kept as soon as it can be. */
  #resume(nodes, covered) {
    let left;
    try { left = decodeChange(this.tail.get()); } catch { /* There is none. */ }
    // It counts from the change that its page had last heard was kept: that one may have come yet. One that came later has what is in this, and more.
    if (!left || left.id === covered || (left.after !== this.sequence && left.after !== this.sequence - 1)) {
      this.tail.remove();
      return;
    }
    // To put something into a folder is to change it, which is not so here.
    const dates = new Map([...nodes.values()].map((node) => [node, node.modified]));
    for (const number of left.gone) if (nodes.get(number)?.parent) this.files.unlink(nodes.get(number));
    for (const { k, s, isNew } of left.rows) {
      if (nodes.has(k) || isNew === false) continue;
      const node = s === undefined ? new Directory() : new File();
      node.kept = new Kept(k);
      nodes.set(k, node);
    }
    const rows = left.rows.filter(({ k, p }) => nodes.has(k) && (k === 0 || nodes.has(p)));
    // First all that move are taken out: a folder may now be in one that was in it.
    const moving = rows.filter(({ k, p, n }) => k !== 0 && (nodes.get(k).parent !== nodes.get(p) || nodes.get(k).name !== n));
    for (const { k } of moving) if (nodes.get(k).parent) this.files.unlink(nodes.get(k));
    for (const { k, p, n } of moving) this.files.link(nodes.get(p), n, nodes.get(k));
    for (const { k, s, isNew, ranges } of rows) {
      const node = nodes.get(k);
      if (s === undefined) continue;
      if (isNew) {
        node.kept.isNew = true;
        node.resize(0);
      }
      node.resize(s);
      for (const [at, bytes] of ranges) node.write(bytes, at);
    }
    for (const [node, date] of dates) node.modified = date;
    for (const { k, m } of rows) {
      nodes.get(k).modified = m;
      this.changed(nodes.get(k));
    }
    this.#lastNumber = Math.max(this.#lastNumber, ...left.gone, ...left.rows.map(({ k }) => k));
    this.#tail = left.id;
    // The next change is the first after this one, from which it counts then.
    if (left.after !== this.sequence) this.#putAway();
  }
  /** What was in a folder that is gone, and has not found another place. */
  #dropLost(nodes) {
    for (const node of nodes.values()) {
      if (node.parent || node === this.home) continue;
      this.files.empty('', node);
      if (node instanceof File) node.drop();
      this.changed(node);
    }
  }
  /** That is a change of its own, and the first: what is to be kept may need the room. */
  #emptyCaches() {
    this.#settle();
    const inThem = [];
    const walk = (node) => {
      if (node !== this.caches && node.kept && !node.kept.isNew) inThem.push(node.kept.number);
      if (node instanceof Directory) node.entries.forEach(walk);
    };
    walk(this.caches);
    this.files.empty('', this.caches);
    if (inThem.length === 0) return;
    this.#settle();
    for (const number of inThem) this.#next.gone.delete(number);
    this.#send([], new Set(), new Set(inThem));
  }

  // What the tree asks and tells.

  changed(node, isMoved = false) {
    if (this.isReadOnly) return;
    this.#touched.add(node);
    this.#count(node, isMoved);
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
  /** Whether there is room for it, with all that is not kept yet. */
  refusal(node, { from = 0, to = 0, comes }) {
    if (!this.#isIn(node, this.home)) return Errno.ok;
    // The caches are nothing to lose.
    if (this.isReadOnly) return this.#isIn(node, this.caches) ? Errno.ok : Errno.readOnly;
    let more = 0;
    if (comes) {
      if (this.#isIn(comes, this.home)) return Errno.ok;
      more = this.#sizeWithin(comes);
    } else if (from >= to) return Errno.ok;
    // What is written once more before it is kept takes nothing more.
    else more = !node.kept || node.kept.isNew ? Math.max(0, to - node.size) : node.kept.unkept.missing(Math.min(from, node.size), to);
    if (more + this.#taken + (this.#sent?.size ?? 0) <= this.room) return Errno.ok;
    // Room may have been made elsewhere, for whoever tries it again. Of what is not kept yet it is known once that is.
    if (!this.#trouble && !this.#isMeasuring) {
      this.#isMeasuring = true;
      this.post({ measure: true });
    }
    return Errno.noSpace;
  }
  measured(room) {
    this.#isMeasuring = false;
    if (!this.#trouble) this.room = room;
  }
  #sizeWithin(node) {
    if (node instanceof File) return bytesOf(node);
    return [...node.entries.values()].reduce((sum, entry) => sum + ROW + this.#sizeWithin(entry), 0);
  }
  /** Keeps `#takes` as it is. One that has come or gone did so with all that is in it. */
  #count(node, isMoved, isIn = this.#isIn(node, this.home), isFirst = true) {
    const size = bytesOf(node);
    const takes = isIn && (isFirst || !node.kept || size > 0) ? ROW + size : 0;
    this.#taken += takes - (this.#takes.get(node) ?? 0);
    if (takes > 0) this.#takes.set(node, takes); else this.#takes.delete(node);
    if (isMoved && node instanceof Directory) for (const entry of node.entries.values()) this.#count(entry, true, isIn, false);
  }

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
      this.#unread.delete(node);
      node.kept = undefined;
      if (node instanceof Directory) node.entries.forEach(leave);
    };
    for (const node of this.#touched) if (this.#isIn(node, this.home)) enter(node); else leave(node);
    this.#touched.clear();
  }
  #describe(node, withSent) {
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
  }

  /** Hands on what has changed, unless something is on its way: then with what else comes until that is there. */
  #hand() {
    if (this.isReadOnly) return;
    this.#settle();
    const { nodes, gone } = this.#next;
    if (!this.#sent && (nodes.size > 0 || gone.size > 0 || this.packs.released.length > 0)) {
      const rows = [], unread = [];
      for (const node of nodes) {
        if (!node.kept) continue;
        try {
          rows.push(this.#describe(node, false));
          this.#unread.delete(node);
        } catch (error) {
          console.error(`[files] ${error.message}`);
          unread.push(node);
        }
      }
      // A page that is being left reads nothing any more. Else one file that cannot be read is no reason to lose the others.
      if (unread.length === 0 || !globalThis.document?.hidden) {
        for (const node of unread) {
          nodes.delete(node);
          this.#unread.add(node);
        }
        this.#next = { nodes: new Set(), gone: new Set() };
        this.#send(rows, nodes, gone);
      }
      if (unread.length > 0) this.#fail('failed');
    }
    if (globalThis.document?.hidden) this.leaveTail();
  }
  #send(rows, nodes, gone) {
    const released = this.packs.released.splice(0);
    const isUsers = [...nodes].some((node) => node instanceof File && !this.#isIn(node, this.caches) && !node.name.endsWith('.plist'));
    // Nothing is left out of it then, so that what was put away is in it.
    const covers = this.#next.nodes.size + this.#next.gone.size + this.#unread.size === 0 ? this.#tail : undefined;
    let size = 0;
    for (const node of nodes) {
      node.kept.send();
      size += this.#takes.get(node) ?? 0;
      this.#takes.delete(node);
    }
    this.#taken -= size;
    this.#sent = { nodes, gone, released, covers, isUsers, size };
    this.post({ number: ++this.#change, change: { rows, gone: [...gone], released, covers } }, rows.flatMap(({ ranges = [] }) => ranges.map(([, bytes]) => bytes.buffer)));
  }
  /** Tells the user, and tries it again: room may have been made elsewhere. */
  #fail(trouble) {
    if (this.#trouble !== trouble) this.notify(trouble);
    this.#trouble = trouble;
    clearTimeout(this.again);
    this.again = setTimeout(() => {
      this.#takeUnread();
      this.#ask();
    }, TRIES_AGAIN_AFTER);
    this.again.unref?.();
  }
  #takeUnread() {
    const unread = [...this.#unread];
    this.#unread.clear();
    unread.forEach((node) => this.changed(node));
  }

  /** What the worker says of a change. */
  answer({ sequence, room, settled, failed }) {
    const { nodes, gone, released, covers, isUsers, size } = this.#sent;
    this.#sent = undefined;
    if (failed) {
      for (const node of nodes) {
        if (!node.kept) continue;
        node.kept.takeBack();
        this.#next.nodes.add(node);
        this.#count(node, false);
      }
      for (const number of gone) this.#next.gone.add(number);
      this.packs.released.push(...released);
      const isFull = failed.name === 'QuotaExceededError';
      console.error(`[files] The latest changes are not kept: ${failed.message || failed.name}`);
      // Nothing more is taken until some of this is removed, which then counts at once. A full disk may have less than the browser says.
      if (isFull) this.room = Math.min(room ?? Infinity, size - 1);
      this.#fail(isFull ? 'full' : 'failed');
      if (this.#isLeaving) this.#leave();
      return;
    }
    this.sequence = sequence;
    this.room = room ?? this.room - size;
    for (const node of nodes) if (node.kept) node.kept.sent = undefined;
    const files = new Map([...nodes].filter((node) => node.kept).map((node) => [node.kept.number, node]));
    for (const { k, pack, file } of settled) {
      const node = files.get(k);
      if (!this.mayWait || !node || node.kept.unkept.list.length > 0 || this.#touched.has(node) || this.#next.nodes.has(node)) this.packs.released.push(pack);
      else {
        this.packs.give({ id: pack, file });
        node.standOn(new KeptContent([[pack, 0, 0, node.size]], node.size, this.packs));
      }
    }
    if (this.#tail && (covers === this.#tail || this.isKept)) {
      this.tail.remove();
      this.#tail = undefined;
    }
    // Whatever is left was changed since, or could not be read again.
    if (this.#trouble && nodes.size > 0 && this.#unread.size === 0) {
      this.#trouble = undefined;
      this.notify(undefined);
    }
    if (isUsers) this.onKept();
    this.#hand();
    if (this.#isLeaving && !this.#sent) this.#leave();
  }

  get isKept() { return this.isReadOnly || !(this.#sent || this.#touched.size + this.#next.nodes.size + this.#next.gone.size + this.#unread.size > 0); }

  /** The page may be gone at any moment. Whether nothing is lost then. */
  leaveTail() { return this.isKept || this.#putAway(); }
  /** What was put away before stays if this cannot be: it is less, but as whole. */
  #putAway() {
    this.#settle();
    const nodes = new Set([...this.#sent?.nodes ?? [], ...this.#next.nodes, ...this.#unread]);
    const size = [...nodes].reduce((sum, node) => sum + (node.kept && node instanceof File ? (node.kept.all.isNew ? node.size : node.kept.all.unkept.size(node.size)) : 0), 0);
    if (size > MOST_AT_ONCE) return false;
    const id = `${this.sequence}-${Math.random()}`;
    try {
      this.tail.set(encodeChange({
        id, after: this.sequence, rows: [...nodes].filter((node) => node.kept).map((node) => this.#describe(node, true)), gone: [...this.#sent?.gone ?? [], ...this.#next.gone],
      }));
    } catch { return false; }
    this.#tail = id;
    return true;
  }

  /** Another page wants the files: it has them once all is kept, or put away for it. */
  giveUp() {
    this.#isLeaving = true;
    this.#hand();
    if (!this.#sent) this.#leave();
  }
  #leave() {
    this.#isLeaving = false;
    if (!this.leaveTail()) {
      this.post({ stays: true });
      return;
    }
    this.isReadOnly = true;
    clearTimeout(this.again);
    this.post({ leave: true });
    this.notify('elsewhere');
  }
}

/** For a page whose browser may not say why it gives no files. */
class NoFiles extends Error {}

export async function keepFiles(files, { home, id, caches, notify = () => {} }) {
  const key = `neovaldi-files:${id}`;
  const text = (use) => { try { return use(localStorage); } catch { return undefined; } };
  const tail = { get: () => localStorage.getItem(key), set: (value) => localStorage.setItem(key, value), remove: () => text((storage) => storage.removeItem(key)) };
  let mayWait = true;
  try { readFileNow(new Blob(['a']), 0, 1); } catch { mayWait = false; }
  let worker;
  let kept;
  let opened;
  try {
    if (!globalThis.navigator?.storage?.getDirectory) throw new NoFiles('It has no private file system');
    worker = new Worker(new URL('./page_files_worker.mjs', import.meta.url), { type: 'module' });
    opened = await new Promise((resolve, reject) => {
      setTimeout(() => reject(new Error('It does not answer')), PATIENCE);
      worker.onerror = (event) => reject(new Error(event.message || 'Its worker does not start'));
      worker.onmessage = ({ data }) => {
        if (data.opened) resolve(data.opened);
        else if (data.keepsNothing) reject(new NoFiles(data.keepsNothing));
        else if (data.refused) reject(new Error(data.refused));
        else if (data.asked) kept.giveUp();
        else if (data.free) location.reload();
        else if (data.stays) notify('elsewhere');
        else if (data.left) notify('left');
        else if (data.number !== undefined) kept.answer(data);
        else if (data.measured !== undefined) kept.measured(data.measured);
      };
      worker.postMessage({ open: { id } });
    });
    // Where a request may not wait, all of it is in memory.
    if (!mayWait) {
      await Promise.all(opened.packs.map(async (pack) => {
        pack.bytes ??= new Uint8Array(await pack.file.arrayBuffer());
        pack.file = undefined;
      }));
    }
  } catch (error) {
    worker?.terminate();
    if (error instanceof NoFiles) {
      console.warn(`[files] This browser keeps no files of the app: they are gone when the page is closed (${error.message})`);
      for (const path of [home, caches]) files.makeDirectory(path);
      return undefined;
    }
    // There may be files, which the app is not to take for lost, nor what it writes for kept.
    console.error(`[files] The files of the app cannot be opened: ${error.message}`);
    kept = new KeptFiles(files, { home, caches }, { rows: [], packs: [], isReadOnly: true });
    notify('unopened');
    return kept;
  }
  const isFull = `${key}:full`;
  const tell = (what) => {
    if (what === 'full') text((storage) => storage.setItem(isFull, 'yes'));
    notify(what);
  };
  // Before the app starts, as a device does: never while it runs.
  const emptiesCaches = !opened.isReadOnly && (text((storage) => storage.getItem(isFull)) !== null || await hasLittleRoom(opened.room));
  if (emptiesCaches) text((storage) => storage.removeItem(isFull));
  kept = new KeptFiles(files, {
    home, caches, notify: tell, tail, mayWait, emptiesCaches, post: (message, given = []) => worker.postMessage(message, given), kept: askToKeep,
  }, opened);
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
