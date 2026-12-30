// Files for an app module, in memory: what WASI programs open, read and list. They are there for as
// long as the page is; what the user is to keep is handed over as a download (page_native_app.mjs).
//
//   const files = new MemoryFiles();
//   files.write('/tmp/a.txt', bytes); files.read('/tmp/a.txt')
//   files.create('/tmp/a.txt')   a new file, for what is written in parts: { size, write(bytes, at) }
//   files.provide('/usr/a', () => bytes)   a file whose content is made when it is first asked for
//   files.wasi(() => memory)   the functions of wasi_snapshot_preview1 that have to do with files

const Errno = { ok: 0, badDescriptor: 8, exists: 20, invalid: 28, isDirectory: 31, noEntry: 44, notDirectory: 54, notEmpty: 55 };
const FileType = { directory: 3, regular: 4 };
const ALL_RIGHTS = 0xffffffffffffffffn;
const ROOT_DESCRIPTOR = 3;

class Failure extends Error {
  constructor(errno, path = '') {
    super(`File error ${errno} ${path}`);
    this.errno = errno;
  }
}

let nextNode = 1n;
class Directory {
  id = nextNode++;
  modified = Date.now();
  entries = new Map();
}
class File {
  id = nextNode++;
  modified = Date.now();
  #room = new Uint8Array(0);
  size = 0;
  /** Gives the content of a file that has none yet. */
  make;
  get content() { return this.#room.subarray(0, this.size); }
  resize(size) {
    if (size > this.#room.length) {
      // Twice what it was: a file is mostly written in many small parts.
      const room = new Uint8Array(Math.max(size, this.#room.length * 2));
      room.set(this.content);
      this.#room = room;
    } else if (size < this.size) this.#room.fill(0, size, this.size);
    this.size = size;
    this.modified = Date.now();
  }
  write(bytes, at) {
    if (at + bytes.length > this.size) this.resize(at + bytes.length);
    this.#room.set(bytes, at);
    this.modified = Date.now();
  }
}

export class MemoryFiles {
  #root = new Directory();
  #open = new Map([[ROOT_DESCRIPTOR, { node: this.#root, at: 0, appends: false }]]);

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

  makeDirectory(path) {
    let node = this.#root;
    for (const name of path.split('/').filter(Boolean)) {
      if (!node.entries.has(name)) node.entries.set(name, new Directory());
      node = node.entries.get(name);
      if (!(node instanceof Directory)) throw new Failure(Errno.notDirectory, path);
    }
  }
  create(path) {
    this.makeDirectory(path.slice(0, path.lastIndexOf('/')));
    const { parent, name } = this.#place(path);
    const file = new File();
    parent.entries.set(name, file);
    return file;
  }
  write(path, bytes) { this.create(path).write(bytes, 0); }
  provide(path, make) {
    this.write(path, new Uint8Array(0));
    this.#find(path).make = make;
  }
  read(path) {
    const node = this.#find(path);
    if (node instanceof Directory) throw new Failure(Errno.isDirectory, path);
    return node.content.slice();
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
      if (flags & 8) node.modified = Date.now();
      else if (flags & 4) node.modified = Number(time) / 1e6;
    };
    const readAt = (known, at, list, count) => {
      let done = 0;
      for (const part of vectors(list, count)) {
        const got = known.node.content.subarray(at + done, at + done + part.length);
        part.set(got);
        done += got.length;
        if (got.length < part.length) break;
      }
      return done;
    };
    const writeAt = (known, at, list, count) => {
      let done = 0;
      for (const part of vectors(list, count)) {
        known.node.write(part, at + done);
        done += part.length;
      }
      return done;
    };
    const remove = (from, path, size, wanted) => {
      const { parent, name, node } = this.#place(text(path, size), directory(from));
      if (!node) throw new Failure(Errno.noEntry);
      if (!parent) throw new Failure(Errno.invalid);
      if (!(node instanceof wanted)) throw new Failure(wanted === File ? Errno.isDirectory : Errno.notDirectory);
      if (node instanceof Directory && node.entries.size > 0) throw new Failure(Errno.notEmpty);
      parent.entries.delete(name);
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
      fd_filestat_set_size: (descriptor, size) => file(descriptor).node.resize(Number(size)),
      fd_filestat_set_times: (descriptor, accessed, modified, flags) => touch(opened(descriptor).node, modified, flags),
      fd_close: (descriptor) => {
        opened(descriptor);
        if (descriptor !== ROOT_DESCRIPTOR) this.#open.delete(descriptor);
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
          node = new File();
          place.parent.entries.set(place.name, node);
        }
        if (wantsDirectory && !(node instanceof Directory)) throw new Failure(Errno.notDirectory);
        if (empties) {
          if (node instanceof Directory) throw new Failure(Errno.isDirectory);
          node.resize(0);
        }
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
        parent.entries.set(name, new Directory());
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
        const holds = (node) => node === next.parent || (node instanceof Directory && [...node.entries.values()].some(holds));
        if (holds(old.node)) throw new Failure(Errno.invalid);
        old.parent.entries.delete(old.name);
        next.parent.entries.set(next.name, old.node);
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
