// The files of an app module: what WASI programs open, read and list. The tree and what was written since the page began are in
// memory. Of a folder that is kept (page_kept_files.mjs), what earlier pages wrote is fetched when it is read.
//
//   const files = new MemoryFiles();
//   files.write('/tmp/a.txt', bytes); files.read('/tmp/a.txt')
//   files.create('/tmp/a.txt')   a new file, for what is written in parts: { size, write(bytes, at) }
//   files.lend('/tmp/a.txt')     { blob, giveBack() }: its content as it is now, as a Blob for which nothing is fetched that is not in memory.
//                                Whatever happens to the file, the Blob can be read until it is given back
//   files.place('/a.txt', bytes)   a file of the page's own, which the program finds. Nobody is asked, and it may be in a folder that only reads
//   files.provide('/usr/a', () => bytes)   a file whose content is made when it is first asked for
//   files.remove('/tmp/a.txt'), files.empty('/tmp')      the second removes what is in a directory
//   files.wasi(() => memory)   the functions of wasi_snapshot_preview1 that have to do with files
//
// Whoever keeps a folder sets `files.keeper`: { changed(node, isMoved), refusal(node, { from, to, comes }) -> an Errno or 0 }. It hears of each
// node that has another place, content or date, and is asked before the program changes something: with the part of a file that is to be written,
// or with what is to come into a directory.

export const Errno = {
  ok: 0, badDescriptor: 8, exists: 20, invalid: 28, inputOutput: 29, isDirectory: 31, noEntry: 44, noSpace: 51, notDirectory: 54, notEmpty: 55, readOnly: 69,
};
const FileType = { directory: 3, regular: 4 };
const ALL_RIGHTS = 0xffffffffffffffffn, MAY_WRITE = 1n << 6n;
const ROOT_DESCRIPTOR = 3;

export class Failure extends Error {
  constructor(errno, path = '') {
    super(`File error ${errno} ${path}`);
    this.errno = errno;
  }
}

let nextNode = 1n;
/** What stands at a place of the tree: `parent` and `name`, or nowhere. `kept` is for the keeper. */
class Node {
  id = nextNode++;
  modified = Date.now();
  parent;
  name = '';
  kept;
}
export class Directory extends Node {
  entries = new Map();
}

/** What was written is held in blocks of this size, and what is beneath it is fetched in parts of the other: to change a few bytes here and there
 *  in a large file is not to hold all of it. */
const BLOCK = 1 << 16, FETCHED = 1 << 20;
/** What was fetched last. A program mostly reads on where it was. */
let fetched = { file: undefined, index: 0, bytes: undefined };

export class File extends Node {
  size = 0;
  /** How many descriptors it is open by: it is there for them when it has no place any more. */
  opens = 0;
  /** Gives the content of a file that has none yet. */
  make;
  /** The blocks that were written, by their number; no longer than what was written in them. */
  #blocks = new Map();
  /** What it has beneath them: { size, read(at, length) -> bytes, cut(size), drop(), parts(from, to) -> for a Blob, hold() -> what ends that }. */
  #base;

  /** Stands on what is kept from now on, and holds nothing itself. */
  standOn(base) {
    this.#blocks.clear();
    if (fetched.file === this) fetched = {};
    if (this.#base !== base) this.#base?.drop();
    this.#base = base;
  }
  /** Nobody can reach it any more. */
  drop() { this.standOn(undefined); }

  /** What is beneath the block of this number, which may be less than one. */
  #fetch(block) {
    const at = block * BLOCK;
    if (!this.#base || at >= this.#base.size) return new Uint8Array(0);
    const index = Math.floor(at / FETCHED), from = index * FETCHED;
    if (fetched.file !== this || fetched.index !== index) {
      fetched = { file: this, index, bytes: this.#base.read(from, Math.min(FETCHED, this.#base.size - from)) };
    }
    return fetched.bytes.subarray(at - from, at - from + BLOCK);
  }
  /** A block to write in, with room up to `end`. What lies `from` there to the end is written now. */
  #room(index, from, end) {
    let block = this.#blocks.get(index);
    if (!block) {
      const beneath = this.#base ? Math.min(BLOCK, this.#base.size - index * BLOCK) : 0;
      block = beneath > 0 && (from > 0 || end < beneath) ? this.#fetch(index).slice() : new Uint8Array(0);
    }
    if (block.length < end) {
      // Twice what it was: a file is mostly written in many small parts.
      const larger = new Uint8Array(Math.min(BLOCK, Math.max(end, block.length * 2)));
      larger.set(block);
      block = larger;
    }
    this.#blocks.set(index, block);
    return block;
  }

  resize(size) {
    if (size > this.size) this.kept?.unkept.add(this.size, size);
    if (size < this.size) {
      for (const [index, block] of this.#blocks) {
        const end = size - index * BLOCK;
        if (end <= 0) this.#blocks.delete(index);
        else if (end < block.length) block.fill(0, end);
      }
      if (size === 0) this.drop();
      else if (this.#base?.size > size) {
        this.#base.cut(size);
        if (fetched.file === this) fetched = {};
      }
    }
    this.size = size;
    this.modified = Date.now();
  }
  write(bytes, at) {
    // Nothing, which also makes it no longer.
    if (bytes.length === 0) return;
    if (at + bytes.length > this.size) this.resize(at + bytes.length);
    for (let done = 0; done < bytes.length;) {
      const index = Math.floor((at + done) / BLOCK), from = (at + done) % BLOCK;
      const part = bytes.subarray(done, done + BLOCK - from);
      this.#room(index, from, from + part.length).set(part, from);
      done += part.length;
    }
    this.kept?.unkept.add(at, at + bytes.length);
    this.modified = Date.now();
    this.owner?.keeper?.changed(this);
  }
  /** Fills `into` with what there is from `at` on. How much that was. */
  read(at, into) {
    const size = Math.max(0, Math.min(into.length, this.size - at));
    for (let done = 0; done < size;) {
      const index = Math.floor((at + done) / BLOCK), from = (at + done) % BLOCK;
      const length = Math.min(BLOCK - from, size - done);
      const part = (this.#blocks.get(index) ?? this.#fetch(index)).subarray(from, from + length);
      into.set(part, done);
      if (part.length < length) into.fill(0, done + part.length, done + length);
      done += length;
    }
    return size;
  }
  slice(from = 0, to = this.size) {
    const bytes = new Uint8Array(to - from);
    this.read(from, bytes);
    return bytes;
  }
  /** Its content as it is now, for as long as somebody has it. */
  lend() {
    const parts = [];
    const giveBack = this.#base?.hold() ?? (() => {});
    for (let at = 0; at < this.size; at += BLOCK) {
      const end = Math.min(this.size, at + BLOCK);
      const isBeneath = !this.#blocks.has(at / BLOCK) && end <= (this.#base?.size ?? 0);
      if (isBeneath) parts.push(...this.#base.parts(at, end));
      else parts.push(this.slice(at, end));
    }
    return { blob: new Blob(parts), giveBack };
  }
}

export class MemoryFiles {
  #root = new Directory();
  #open = new Map([[ROOT_DESCRIPTOR, { node: this.#root, at: 0, appends: false }]]);
  keeper;

  constructor() { this.makeDirectory('/tmp'); }

  // The directory that a path is in, and its last name; the root has no name.
  #place(path, from = this.#root) {
    const trail = [from];
    const names = path.split('/').filter((name) => name && name !== '.');
    let last;
    names.forEach((name, index) => {
      if (name === '..') {
        if (trail.length > 1) trail.pop();
        last = undefined;
        return;
      }
      const parent = trail[trail.length - 1];
      if (!(parent instanceof Directory)) throw new Failure(Errno.notDirectory, path);
      last = { parent, name, node: parent.entries.get(name) };
      const make = last.node?.make;
      if (make) {
        last.node.make = undefined;
        last.node.write(make(), 0);
      }
      if (index === names.length - 1) return;
      if (!last.node) throw new Failure(Errno.noEntry, path);
      trail.push(last.node);
    });
    return last ?? { parent: undefined, name: '', node: trail[trail.length - 1] };
  }
  #find(path, from) {
    const { node } = this.#place(path, from);
    if (!node) throw new Failure(Errno.noEntry, path);
    return node;
  }

  /** Gives a node a place, or another. What had it is gone. */
  link(parent, name, node) {
    if (node.parent) this.unlink(node);
    const old = parent.entries.get(name);
    if (old) this.unlink(old);
    parent.entries.set(name, node);
    Object.assign(node, { parent, name, owner: this });
    this.#entriesChanged(parent, node);
  }
  unlink(node) {
    const { parent } = node;
    parent.entries.delete(node.name);
    node.parent = undefined;
    if (node instanceof File && node.opens === 0) this.#leave(node);
    this.#entriesChanged(parent, node);
  }
  // After the turn: a file that is only moved is put somewhere else at once.
  #leave(file) { queueMicrotask(() => { if (!file.parent && file.opens === 0) file.drop(); }); }
  #entriesChanged(parent, node) {
    parent.modified = Date.now();
    this.keeper?.changed(parent);
    this.keeper?.changed(node, true);
  }
  /** Asks the keeper of a folder whether something in it may be changed. */
  #ask(node, change = {}) {
    const refusal = this.keeper?.refusal(node, change) ?? 0;
    if (refusal) throw new Failure(refusal);
  }

  /** The directory of this path, which is made where there is none. */
  makeDirectory(path) {
    let node = this.#root;
    for (const name of path.split('/').filter(Boolean)) {
      if (!node.entries.has(name)) this.link(node, name, new Directory());
      node = node.entries.get(name);
      if (!(node instanceof Directory)) throw new Failure(Errno.notDirectory, path);
    }
    return node;
  }
  create(path, isOfPage = false) {
    this.makeDirectory(path.slice(0, path.lastIndexOf('/')));
    const { parent, name } = this.#place(path);
    if (!isOfPage) this.#ask(parent);
    const file = new File();
    this.link(parent, name, file);
    return file;
  }
  empty(path, node = this.#find(path)) {
    if (node instanceof Directory) for (const entry of [...node.entries.values()]) { this.empty(path, entry); this.unlink(entry); }
  }
  remove(path) {
    this.empty(path);
    this.unlink(this.#find(path));
  }
  write(path, bytes) { this.create(path).write(bytes, 0); }
  place(path, bytes) { this.create(path, true).write(bytes, 0); }
  provide(path, make) {
    this.place(path, new Uint8Array(0));
    this.#find(path).make = make;
  }
  read(path) {
    const node = this.#find(path);
    if (node instanceof Directory) throw new Failure(Errno.isDirectory, path);
    return node.slice();
  }
  lend(path) {
    const node = this.#find(path);
    if (node instanceof Directory) throw new Failure(Errno.isDirectory, path);
    return node.lend();
  }

  /** The paths of all files in a directory, and in those in it. */
  list(path) {
    const found = [];
    const walk = (node, at) => {
      if (node instanceof Directory) for (const [name, entry] of node.entries) walk(entry, `${at}/${name}`);
      else found.push(at);
    };
    walk(this.#find(path), path);
    return found;
  }

  wasi(memory) {
    const view = () => new DataView(memory().buffer);
    const bytes = (at, size) => new Uint8Array(memory().buffer, at, size);
    const text = (at, size) => new TextDecoder().decode(bytes(at, size));
    const opened = (descriptor) => {
      const known = this.#open.get(descriptor);
      if (!known) throw new Failure(Errno.badDescriptor);
      return known;
    };
    const directory = (descriptor) => {
      const { node } = opened(descriptor);
      if (!(node instanceof Directory)) throw new Failure(Errno.notDirectory);
      return node;
    };
    const file = (descriptor) => {
      const known = opened(descriptor);
      if (known.node instanceof Directory) throw new Failure(Errno.isDirectory);
      return known;
    };
    const vectors = (at, count) => Array.from({ length: count }, (_, i) =>
      bytes(view().getUint32(at + i * 8, true), view().getUint32(at + i * 8 + 4, true)));
    const type = (node) => (node instanceof Directory ? FileType.directory : FileType.regular);
    const describe = (node, out) => {
      const time = BigInt(Math.round(node.modified * 1000)) * 1000n;
      bytes(out, 64).fill(0);
      view().setBigUint64(out + 8, node.id, true);
      view().setUint8(out + 16, type(node));
      view().setBigUint64(out + 24, 1n, true);
      view().setBigUint64(out + 32, BigInt(node.size ?? 0), true);
      for (const field of [40, 48, 56]) view().setBigUint64(out + field, time, true);
    };
    const touch = (node, time, flags) => {
      if (!(flags & 12)) return;
      this.#ask(node);
      node.modified = flags & 8 ? Date.now() : Number(time) / 1e6;
      this.keeper?.changed(node);
    };
    const readAt = (known, at, list, count) => {
      let done = 0;
      for (const part of vectors(list, count)) {
        const got = known.node.read(at + done, part);
        done += got;
        if (got < part.length) break;
      }
      return done;
    };
    const writeAt = (known, at, list, count) => {
      const parts = vectors(list, count);
      this.#ask(known.node, { from: at, to: at + parts.reduce((sum, part) => sum + part.length, 0) });
      let done = 0;
      for (const part of parts) {
        known.node.write(part, at + done);
        done += part.length;
      }
      return done;
    };
    const remove = (from, path, size, wanted) => {
      const { parent, node } = this.#place(text(path, size), directory(from));
      if (!node) throw new Failure(Errno.noEntry);
      if (!parent) throw new Failure(Errno.invalid);
      if (!(node instanceof wanted)) throw new Failure(wanted === File ? Errno.isDirectory : Errno.notDirectory);
      if (node instanceof Directory && node.entries.size > 0) throw new Failure(Errno.notEmpty);
      this.#ask(parent);
      this.unlink(node);
    };

    const functions = {
      fd_prestat_get: (descriptor, out) => {
        if (descriptor !== ROOT_DESCRIPTOR) throw new Failure(Errno.badDescriptor);
        view().setUint32(out, 0, true);
        view().setUint32(out + 4, 1, true);
      },
      fd_prestat_dir_name: (descriptor, out) => { bytes(out, 1)[0] = 0x2f; },
      fd_fdstat_get: (descriptor, out) => {
        const { node, appends } = opened(descriptor);
        bytes(out, 24).fill(0);
        view().setUint8(out, type(node));
        view().setUint16(out + 2, appends ? 1 : 0, true);
        view().setBigUint64(out + 8, ALL_RIGHTS, true);
        view().setBigUint64(out + 16, ALL_RIGHTS, true);
      },
      fd_fdstat_set_flags: (descriptor, flags) => { opened(descriptor).appends = (flags & 1) !== 0; },
      fd_filestat_get: (descriptor, out) => describe(opened(descriptor).node, out),
      fd_filestat_set_size: (descriptor, size) => {
        const { node } = file(descriptor);
        this.#ask(node, { from: node.size, to: Number(size) });
        node.resize(Number(size));
        this.keeper?.changed(node);
      },
      fd_filestat_set_times: (descriptor, accessed, modified, flags) => touch(opened(descriptor).node, modified, flags),
      fd_close: (descriptor) => {
        const { node } = opened(descriptor);
        if (descriptor === ROOT_DESCRIPTOR) return;
        this.#open.delete(descriptor);
        if (!(node instanceof File)) return;
        node.opens -= 1;
        if (!node.parent && node.opens === 0) this.#leave(node);
      },
      fd_sync: (descriptor) => { opened(descriptor); },
      fd_datasync: (descriptor) => { opened(descriptor); },
      fd_advise: (descriptor) => { opened(descriptor); },
      fd_read: (descriptor, list, count, out) => {
        const known = file(descriptor);
        const done = readAt(known, known.at, list, count);
        known.at += done;
        view().setUint32(out, done, true);
      },
      fd_pread: (descriptor, list, count, at, out) => view().setUint32(out, readAt(file(descriptor), Number(at), list, count), true),
      fd_write: (descriptor, list, count, out) => {
        const known = file(descriptor);
        if (known.appends) known.at = known.node.size;
        const done = writeAt(known, known.at, list, count);
        known.at += done;
        view().setUint32(out, done, true);
      },
      fd_pwrite: (descriptor, list, count, at, out) => view().setUint32(out, writeAt(file(descriptor), Number(at), list, count), true),
      fd_seek: (descriptor, offset, from, out) => {
        const known = file(descriptor);
        const at = Number(offset) + (from === 0 ? 0 : from === 1 ? known.at : known.node.size);
        if (at < 0) throw new Failure(Errno.invalid);
        known.at = at;
        view().setBigUint64(out, BigInt(at), true);
      },
      fd_tell: (descriptor, out) => view().setBigUint64(out, BigInt(file(descriptor).at), true),
      fd_readdir: (descriptor, out, size, cookie, used) => {
        // What has been listed when the reading began stays the list, whatever is removed meanwhile.
        const known = opened(descriptor);
        const node = directory(descriptor);
        if (cookie === 0n || !known.list) known.list = [['.', node], ['..', node], ...node.entries];
        let at = 0;
        for (let i = Number(cookie); i < known.list.length && at < size; i++) {
          const [name, child] = known.list[i];
          const content = new TextEncoder().encode(name);
          const entry = new Uint8Array(24 + content.length);
          const head = new DataView(entry.buffer);
          head.setBigUint64(0, BigInt(i + 1), true);
          head.setBigUint64(8, child.id, true);
          head.setUint32(16, content.length, true);
          head.setUint8(20, type(child));
          entry.set(content, 24);
          // One that does not fit is cut: the reader asks for it again.
          const part = entry.subarray(0, size - at);
          bytes(out + at, part.length).set(part);
          at += part.length;
        }
        view().setUint32(used, at, true);
      },
      path_open: (from, follow, path, size, how, rights, inheriting, flags, out) => {
        const place = this.#place(text(path, size), directory(from));
        let { node } = place;
        const [creates, wantsDirectory, isNew, empties] = [1, 2, 4, 8].map((bit) => (how & bit) !== 0);
        if (node && creates && isNew) throw new Failure(Errno.exists);
        if (!node) {
          if (!creates) throw new Failure(Errno.noEntry);
          this.#ask(place.parent);
          node = new File();
          this.link(place.parent, place.name, node);
        } else if (node instanceof File) {
          // To empty a file is mostly to write it anew: where there is no room for that, it stays as it is.
          if (empties) this.#ask(node, { from: 0, to: node.size });
          else if ((rights & MAY_WRITE) !== 0n) this.#ask(node);
        }
        if (wantsDirectory && !(node instanceof Directory)) throw new Failure(Errno.notDirectory);
        if (empties) {
          if (node instanceof Directory) throw new Failure(Errno.isDirectory);
          node.resize(0);
          this.keeper?.changed(node);
        }
        if (node instanceof File) node.opens += 1;
        let descriptor = ROOT_DESCRIPTOR + 1;
        while (this.#open.has(descriptor)) descriptor++;
        this.#open.set(descriptor, { node, at: 0, appends: (flags & 1) !== 0 });
        view().setUint32(out, descriptor, true);
      },
      path_filestat_get: (from, follow, path, size, out) => describe(this.#find(text(path, size), directory(from)), out),
      path_filestat_set_times: (from, follow, path, size, accessed, modified, flags) => touch(this.#find(text(path, size), directory(from)), modified, flags),
      path_create_directory: (from, path, size) => {
        const { parent, name, node } = this.#place(text(path, size), directory(from));
        if (node) throw new Failure(Errno.exists);
        this.#ask(parent);
        this.link(parent, name, new Directory());
      },
      path_remove_directory: (from, path, size) => remove(from, path, size, Directory),
      path_unlink_file: (from, path, size) => remove(from, path, size, File),
      path_rename: (from, path, size, to, target, targetSize) => {
        const old = this.#place(text(path, size), directory(from));
        const next = this.#place(text(target, targetSize), directory(to));
        if (!old.node) throw new Failure(Errno.noEntry);
        if (!old.parent || !next.parent) throw new Failure(Errno.invalid);
        if (next.node === old.node) return;
        if (next.node instanceof Directory) {
          if (!(old.node instanceof Directory)) throw new Failure(Errno.isDirectory);
          if (next.node.entries.size > 0) throw new Failure(Errno.notEmpty);
        } else if (next.node && old.node instanceof Directory) throw new Failure(Errno.notDirectory);
        // Not into itself.
        for (let node = next.parent; node; node = node.parent) if (node === old.node) throw new Failure(Errno.invalid);
        this.#ask(old.parent);
        this.#ask(next.parent, { comes: old.node });
        this.link(next.parent, next.name, old.node);
      },
    };
    return Object.fromEntries(Object.entries(functions).map(([name, run]) => [name, (...args) => {
      try {
        run(...args);
        return Errno.ok;
      } catch (error) {
        if (error instanceof Failure) return error.errno;
        throw error;
      }
    }]));
  }
}
