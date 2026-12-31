// How the files of an app are kept between its pages: in one folder, which one page writes at a time (page_files_worker.mjs).
//
// `table-<n>` is a list of records, each with its length and checksum before it. A record is one change of the app's files, whole: the
// rows of what is new or other, and the numbers of what is gone. A row is a file or a directory by its number, with that of its
// directory, its name, date and size, and where its content lies. The first record of a table has everything there was by then.
// `pack-<n>` holds contents one after the other. Nothing is ever written over: a change is written behind what there is, and counts once
// its record is there. So whatever moment the page is closed at, the next one finds the files as they were before a change, or
// after it.
//
//   const { rows, sequence } = await readStore(folder)         also while another page writes
//   const store = await FileStore.open(folder)                 for the only one that writes. It opens on a full disk too, where the first change then fails
//   store.contents()    -> { rows, packs: [{ id, bytes | file }] }     what the page begins with
//   await store.change({ rows, gone, released, covers })    -> { settled: [{ k, pack, file }] }, or throws, and then nothing is changed
//   store.sequence, store.covered      how many changes there were, and the last `covers` that one of them had: what the page put away elsewhere under that
//                                      name (page_kept_files.mjs) is in these files
//
// A row to be changed: { k: its number, p: that of its directory, n: name, m: date in ms, s: size, for a file, isNew, ranges: [[at, bytes]] }. What
// `ranges` leave out is as it was, or zeros in a file that `isNew`.
// `released` are the numbers of packs whose File the page needs no more: they are only removed then.
// `folder` is { names(), open(name) -> { getSize, read, write, truncate, flush, close }, file(name) -> a File, remove(name) }, where only what a file
// itself does is at once.

/** A pack that has grown to this is written no more. A larger content has one of its own, so that it is gone at once when the file is. */
export const PACK = 4 << 20;
/** A full disk still has room for this, or nothing could be removed from it. */
const RESERVE = 256 << 10;
/** So many bytes are moved at most before the app starts, to get rid of what nobody needs. */
const MOST_MOVED = 16 << 20;
/** So many pieces a file may be in, before it is written anew: more for a large one, so that this is not much for each change. */
const mostPieces = (size) => Math.max(256, size / 65536);

const CRC = Uint32Array.from({ length: 256 }, (_, value) => {
  for (let bit = 0; bit < 8; bit++) value = value & 1 ? (value >>> 1) ^ 0xedb88320 : value >>> 1;
  return value;
});
const checksum = (bytes) => ~bytes.reduce((sum, byte) => (sum >>> 8) ^ CRC[(sum ^ byte) & 255], -1) >>> 0;

function encodeRecord(record) {
  const text = new TextEncoder().encode(JSON.stringify(record));
  const bytes = new Uint8Array(8 + text.length);
  const head = new DataView(bytes.buffer);
  head.setUint32(0, text.length);
  head.setUint32(4, checksum(text));
  bytes.set(text, 8);
  return bytes;
}
/** The records up to the first that is not whole, and where that begins. */
function decodeRecords(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.length);
  const records = [];
  let at = 0;
  while (at + 8 <= bytes.length) {
    const text = bytes.subarray(at + 8, at + 8 + view.getUint32(at));
    if (text.length < view.getUint32(at) || text.length === 0 || checksum(text) !== view.getUint32(at + 4)) break;
    records.push(JSON.parse(new TextDecoder().decode(text)));
    at += 8 + text.length;
  }
  return { records, size: at };
}

const numbers = (names, kind) => names.filter((name) => name.startsWith(`${kind}-`)).map((name) => Number(name.slice(kind.length + 1))).sort((a, b) => a - b);
const packsOf = (row) => row?.c ?? [];

/** The files as the last whole record leaves them. */
export async function readStore(folder) {
  const names = await folder.names();
  for (const table of numbers(names, 'table').reverse()) {
    const { records, size } = decodeRecords(new Uint8Array(await (await folder.file(`table-${table}`)).arrayBuffer()));
    // A new table counts from its first record on; until then there is the one before.
    if (records.length === 0) continue;
    const rows = new Map();
    for (const { rows: changed, gone } of records) {
      for (const number of gone) rows.delete(number);
      for (const row of changed) rows.set(row.k, row);
    }
    return { rows, sequence: records.at(-1).q, covered: records.at(-1).t, table, size, names };
  }
  return { rows: new Map(), sequence: 0, covered: undefined, table: 0, size: 0, names };
}

/** What a page begins with. A pack that may be written on comes as bytes: a File is of no use once more was written to it. */
async function contentsOf(folder, rows, most) {
  const used = new Set([...rows.values()].flatMap((row) => packsOf(row).map(([pack]) => pack)));
  const packs = await Promise.all([...used].map(async (id) => {
    const file = await folder.file(`pack-${id}`);
    return file.size < most ? { id, bytes: new Uint8Array(await file.arrayBuffer()) } : { id, file };
  }));
  return { rows: [...rows.values()], packs };
}

/** For a page that only reads, while another one writes: what is moved away meanwhile is looked for again. */
export async function readContents(folder, most = PACK) {
  for (let left = 5; ; left -= 1) {
    try {
      return await contentsOf(folder, (await readStore(folder)).rows, most);
    } catch (error) {
      if (left === 0) throw error;
      await new Promise((later) => { setTimeout(later, 50); });
    }
  }
}

export class FileStore {
  #folder;
  #most;
  #rows;
  #sequence;
  #covered;
  #table = { number: 0, size: 0, full: 0, handle: undefined };
  /** By their number: { size, live, isGiven }. A page has the File of one that is given, and says when it needs it no more. */
  #packs = new Map();
  #current = { id: undefined, handle: undefined };
  #lastPack = 0;
  #hasReserve = false;

  /** `most` is how large a pack becomes. */
  static async open(folder, most = PACK) {
    const store = new FileStore();
    store.#most = most;
    store.#folder = folder;
    const { rows, sequence, covered, table, size, names } = await readStore(folder);
    store.#rows = rows;
    store.#covered = covered;
    store.#sequence = sequence;
    const packs = numbers(names, 'pack');
    store.#lastPack = packs.at(-1) ?? 0;
    for (const id of packs) store.#packs.set(id, { size: (await folder.file(`pack-${id}`)).size, live: 0, isGiven: false });
    for (const row of rows.values()) store.#count(row, 1);
    for (const other of numbers(names, 'table')) if (other !== table) await folder.remove(`table-${other}`);
    if (table) {
      const handle = await folder.open(`table-${table}`);
      // What a page that was closed had begun.
      if (handle.getSize() > size) handle.truncate(size);
      // Nor may that page have come to this for the last record, from which this one goes on.
      handle.flush();
      store.#table = { number: table, size, full: size, handle };
    } else {
      try { await store.#beginTable(); } catch (error) { if (error.name !== 'QuotaExceededError') throw error; }
    }
    store.#hasReserve = names.includes('reserve');
    // The last pack that is not full is written on.
    const last = packs.findLast((id) => store.#packs.get(id).live > 0 && store.#packs.get(id).size < most);
    if (last) store.#current = { id: last, handle: await folder.open(`pack-${last}`) };
    await store.#removeUnused();
    try { await store.#gather(MOST_MOVED); } catch (error) { console.warn(`[files] ${error}`); }
    return store;
  }

  get sequence() { return this.#sequence; }
  get covered() { return this.#covered; }

  async contents() {
    this.#closeFull();
    const contents = await contentsOf(this.#folder, this.#rows, this.#most);
    for (const { id, file } of contents.packs) this.#packs.get(id).isGiven = file !== undefined;
    return contents;
  }

  #count(row, sign) { for (const [pack, , , length] of packsOf(row)) this.#packs.get(pack).live += sign * length; }

  async #newPack() {
    const id = ++this.#lastPack;
    const handle = await this.#folder.open(`pack-${id}`);
    this.#packs.set(id, { size: 0, live: 0, isGiven: false });
    return { id, handle };
  }
  async #writable() {
    if (!this.#current.handle) this.#current = await this.#newPack();
    return this.#current;
  }
  #append({ id, handle }, bytes) {
    const pack = this.#packs.get(id);
    const at = pack.size;
    writeAll(handle, bytes, at);
    pack.size += bytes.length;
    return at;
  }
  async #read(row) {
    const bytes = new Uint8Array(row.s);
    for (const [pack, from, at, length] of packsOf(row)) {
      const isCurrent = pack === this.#current.id;
      const handle = isCurrent ? this.#current.handle : await this.#folder.open(`pack-${pack}`);
      try { handle.read(bytes.subarray(at, at + length), { at: from }); } finally { if (!isCurrent) handle.close(); }
    }
    return bytes;
  }

  /** Where a file lies after a change. */
  async #place({ k, s, isNew, ranges }, own) {
    const old = this.#rows.get(k);
    let pieces = isNew ? [] : cut(packsOf(old), s, Infinity);
    const size = ranges.reduce((sum, [, bytes]) => sum + bytes.length, 0);
    let pack;
    if (size >= this.#most) own.push(pack = await this.#newPack());
    else if (size > 0) pack = await this.#writable();
    for (const [at, bytes] of ranges) {
      if (bytes.length === 0) continue;
      pieces = [...cut(pieces, at, at + bytes.length), [pack.id, this.#append(pack, bytes), at, bytes.length]];
    }
    pieces = join(pieces);
    if (pieces.length <= mostPieces(s)) return pieces;
    const whole = await this.#read({ s, c: pieces });
    pack = s >= this.#most ? await this.#newPack() : await this.#writable();
    if (s >= this.#most) own.push(pack);
    return [[pack.id, this.#append(pack, whole), 0, s]];
  }

  async change({ rows, gone, released = [], covers }) {
    for (const id of released) if (this.#packs.has(id)) this.#packs.get(id).isGiven = false;
    // First: the change may need their room.
    if (released.length > 0) await this.#removeUnused().catch((error) => console.warn(`[files] ${error}`));
    try {
      return await this.#change(rows, gone, covers);
    } catch (error) {
      const isSmall = rows.every(({ ranges = [] }) => ranges.reduce((sum, [, bytes]) => sum + bytes.length, 0) < RESERVE / 8);
      if (error.name !== 'QuotaExceededError' || !this.#hasReserve || !isSmall) throw error;
      await this.#folder.remove('reserve');
      this.#hasReserve = false;
      return this.#change(rows, gone, covers);
    }
  }
  async #change(rows, gone, covers = this.#covered) {
    if (!this.#table.handle) await this.#beginTable();
    const own = [];
    const before = { id: this.#current.id, size: this.#packs.get(this.#current.id)?.size ?? 0 };
    let changed;
    try {
      changed = [];
      for (const { ranges, isNew, ...row } of rows) changed.push(row.s === undefined ? row : { ...row, c: ranges ? await this.#place({ ...row, isNew, ranges }, own) : packsOf(this.#rows.get(row.k)) });
      // First what is meant, then what says so.
      if (this.#current.handle && this.#packs.get(this.#current.id).size > (this.#current.id === before.id ? before.size : 0)) this.#current.handle.flush();
      for (const { handle } of own) handle.flush();
      if (rows.length > 0 || gone.length > 0) this.#record({ q: this.#sequence + 1, t: covers, rows: changed, gone });
    } catch (error) {
      await this.#undo(before, own);
      throw error;
    }
    for (const { handle } of own) handle.close();
    if (rows.length > 0 || gone.length > 0) [this.#sequence, this.#covered] = [this.#sequence + 1, covers];
    this.#adopt(changed, gone);
    // Once it is written, a large one need not be held by the page any more.
    const settled = [];
    for (const row of changed) {
      const [piece, second] = packsOf(row);
      if (!piece || second || !own.some(({ id }) => id === piece[0]) || piece[3] !== row.s) continue;
      try {
        settled.push({ k: row.k, pack: piece[0], file: await this.#folder.file(`pack-${piece[0]}`) });
        this.#packs.get(piece[0]).isGiven = true;
      } catch { /* Then the page goes on holding it. */ }
    }
    await this.#tidy();
    return { settled };
  }
  #adopt(changed, gone) {
    for (const number of gone) {
      this.#count(this.#rows.get(number), -1);
      this.#rows.delete(number);
    }
    for (const row of changed) {
      this.#count(this.#rows.get(row.k), -1);
      this.#count(row, 1);
      this.#rows.set(row.k, row);
    }
  }
  /** Nothing was changed: what was written for it is not needed. */
  async #undo(before, own) {
    try {
      for (const { id, handle } of own) {
        handle.close();
        this.#packs.delete(id);
        await this.#folder.remove(`pack-${id}`);
      }
      if (this.#current.id !== undefined) {
        const size = this.#current.id === before.id ? before.size : 0;
        this.#current.handle.truncate(size);
        this.#packs.get(this.#current.id).size = size;
      }
      this.#table.handle.truncate(this.#table.size);
    } catch { /* It only takes room, and is removed when it is found the next time. */ }
  }
  #record(record) {
    const bytes = encodeRecord(record);
    writeAll(this.#table.handle, bytes, this.#table.size);
    this.#table.handle.flush();
    this.#table.size += bytes.length;
  }

  /** What is given to a page as a File is written no more. */
  #closeFull() {
    const { id, handle } = this.#current;
    if (id === undefined || this.#packs.get(id).size < this.#most) return false;
    handle.close();
    this.#current = { id: undefined, handle: undefined };
    return true;
  }
  /** What there is to do now and then. Nothing depends on it, so it may fail, as it does on a full disk. */
  async #tidy() {
    try {
      if (this.#closeFull()) await this.#gather(this.#most * 2);
      await this.#removeUnused();
      if (this.#table.size > this.#table.full * 2 + (1 << 18)) await this.#beginTable();
      if (!this.#hasReserve) {
        const reserve = await this.#folder.open('reserve');
        try { writeAll(reserve, new Uint8Array(RESERVE), 0); } finally { reserve.close(); }
        this.#hasReserve = true;
      }
    } catch (error) { if (error.name !== 'QuotaExceededError') console.warn(`[files] ${error}`); }
  }
  async #removeUnused() {
    for (const [id, { live, isGiven }] of this.#packs) {
      if (live > 0 || isGiven || id === this.#current.id) continue;
      this.#packs.delete(id);
      await this.#folder.remove(`pack-${id}`);
    }
  }
  /** Moves what is still needed out of packs that are mostly not, `most` bytes at a time. */
  async #gather(most) {
    const poor = new Set();
    for (const [id, { size, live, isGiven }] of this.#packs) {
      if (isGiven || id === this.#current.id || live > size / 2 || live > most) continue;
      most -= live;
      if (live > 0) poor.add(id);
    }
    if (poor.size > 0) {
      const changed = [];
      for (const row of this.#rows.values()) {
        if (!packsOf(row).some(([pack]) => poor.has(pack))) continue;
        const pieces = [];
        for (const piece of row.c) {
          const [pack, from, at, length] = piece;
          if (!poor.has(pack)) { pieces.push(piece); continue; }
          const bytes = await this.#read({ s: length, c: [[pack, from, 0, length]] });
          const current = await this.#writable();
          pieces.push([current.id, this.#append(current, bytes), at, length]);
        }
        changed.push({ ...row, c: join(pieces) });
      }
      this.#current.handle.flush();
      this.#record({ q: this.#sequence, t: this.#covered, rows: changed, gone: [] });
      this.#adopt(changed, []);
    }
    await this.#removeUnused();
  }
  /** A new table, with only what counts. The old one is there until that is whole. */
  async #beginTable() {
    const old = this.#table;
    const number = old.number + 1;
    const handle = await this.#folder.open(`table-${number}`);
    try {
      handle.truncate(0);
      this.#table = { number, size: 0, full: 0, handle };
      this.#record({ q: this.#sequence, t: this.#covered, rows: [...this.#rows.values()], gone: [] });
      this.#table.full = this.#table.size;
    } catch (error) {
      this.#table = old;
      handle.close();
      await this.#folder.remove(`table-${number}`);
      throw error;
    }
    if (!old.handle) return;
    old.handle.close();
    await this.#folder.remove(`table-${old.number}`);
  }

  /** Another page may write from now on. */
  close() {
    this.#table.handle?.close();
    this.#current.handle?.close();
  }
}

function writeAll(handle, bytes, at) {
  for (let done = 0; done < bytes.length;) {
    const written = handle.write(bytes.subarray(done), { at: at + done });
    // What a disk with no room left does instead of failing.
    if (!(written > 0)) throw new DOMException('Nothing more can be written', 'QuotaExceededError');
    done += written;
  }
}

/** The pieces without what lies between `from` and `to` of the file. */
function cut(pieces, from, to) {
  const left = [];
  for (const piece of pieces) {
    const [pack, start, at, length] = piece;
    if (at + length <= from || at >= to) { left.push(piece); continue; }
    if (at < from) left.push([pack, start, at, from - at]);
    if (at + length > to) left.push([pack, start + to - at, to, at + length - to]);
  }
  return left;
}
/** In their order, with those as one that lie beside each other both here and there. */
function join(pieces) {
  const joined = [];
  for (const piece of pieces.toSorted((a, b) => a[2] - b[2])) {
    const last = joined.at(-1);
    if (last && last[0] === piece[0] && last[1] + last[3] === piece[1] && last[2] + last[3] === piece[2]) last[3] += piece[3];
    else joined.push([...piece]);
  }
  return joined;
}
