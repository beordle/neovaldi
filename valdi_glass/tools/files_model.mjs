// Does anything to the files of a page, by chance, and says what must be there then: for page_kept_files_test.mjs, and in a browser for
// valdi_swiftui/tools/files_check.mjs. It needs nothing but the language.
import { Directory } from '../web/page_files.mjs';
import { Errno } from './wasi_program.mjs';

export const PLACE = { home: '/home', caches: '/home/Library/Caches' };

function check(holds, what) { if (!holds) throw new Error(what); }

export function randomFrom(seed) {
  let state = seed * 2654435761 >>> 0 || 1;
  const next = () => {
    state ^= state << 13; state >>>= 0; state ^= state >>> 17; state ^= state << 5; state >>>= 0;
    return state / 2 ** 32;
  };
  return { chance: (share) => next() < share, below: (n) => Math.floor(next() * n), of: (list) => list[Math.floor(next() * list.length)], bytes: (n) => Uint8Array.from({ length: n }, () => next() * 256) };
}

/** Content as something to compare it by. */
function digest(bytes) {
  let [a, b] = [2166136261, 5381];
  for (const byte of bytes) {
    a = Math.imul(a ^ byte, 16777619);
    b = Math.imul(b, 33) + byte | 0;
  }
  return `${bytes.length} bytes ${(a >>> 0).toString(16)}${(b >>> 0).toString(16)}`;
}
const DIRECTORY = 'directory';

/** Everything in the folder: { path: [what it is, its date] }. What has the date it has in `before` is not read again. */
export function look(files, before = {}) {
  const all = {};
  const walk = (node, path) => {
    if (node instanceof Directory) for (const [name, entry] of node.entries) walk(entry, `${path}/${name}`);
    all[path] = [node instanceof Directory ? DIRECTORY : before[path]?.[1] === node.modified ? before[path][0] : digest(node.slice()), node.modified];
  };
  walk(files.makeDirectory(PLACE.home), PLACE.home);
  return all;
}

/** What a disk would have, written as simply as it can be: { path: bytes, or null for a directory }. */
export class Model {
  all = new Map([['home', null], ['home/Library', null], ['home/Library/Caches', null], ['tmp', null]]);
  /** One that goes on with what is there. */
  static of(files) {
    const model = new Model();
    const walk = (node, path) => {
      model.all.set(path, node instanceof Directory ? null : node.slice());
      if (node instanceof Directory) for (const [name, entry] of node.entries) walk(entry, `${path}/${name}`);
    };
    walk(files.makeDirectory(PLACE.home), PLACE.home.slice(1));
    return model;
  }
  under(path) { return [...this.all.keys()].filter((other) => other === path || other.startsWith(`${path}/`)); }
  move(from, to) {
    const moved = this.under(from).map((path) => [to + path.slice(from.length), this.all.get(path)]);
    for (const path of [...this.under(from), ...this.under(to)]) this.all.delete(path);
    for (const [path, content] of moved) this.all.set(path, content);
  }
}
const changed = (bytes, part, at) => {
  const next = new Uint8Array(Math.max(bytes.length, at + part.length));
  next.set(bytes);
  next.set(part, at);
  return next;
};

/** Does something to both that can be done. */
export function act(random, model, { path, open, put, rename, setDate, wasi }, large) {
  const paths = [...model.all.keys()], folders = paths.filter((at) => model.all.get(at) === null), files = paths.filter((at) => model.all.get(at) !== null);
  const size = () => (random.chance(large) ? random.below(5 << 20) : random.of([0, 1, 10, 300, 3000]));
  const free = () => {
    const at = `${random.of(folders)}/${random.of(['a', 'b', 'c', '文件', 'd e'])}`;
    return at;
  };
  const done = (error) => check(error === 0, `It failed with ${error}`);
  const write = (at, bytes, how) => {
    const { descriptor, error } = open(at, how);
    done(error ?? 0);
    // As a program writes: a part at a time.
    for (let from = 0; from < bytes.length; from += 1 << 20) done(put(descriptor, bytes.subarray(from, from + (1 << 20)), from));
    done(wasi.fd_close(descriptor));
  };
  const kinds = {
    write() {
      const at = free();
      if (model.all.get(at) === null) return;
      const bytes = random.bytes(size());
      write(at, bytes, 1 | 8);
      model.all.set(at, bytes);
    },
    atomic() {
      const at = free();
      if (model.all.get(at) === null) return;
      const bytes = random.bytes(size());
      write(`${at}.new`, bytes, 1 | 8);
      done(rename(`${at}.new`, at));
      model.all.set(at, bytes);
    },
    change() {
      if (files.length === 0) return;
      const at = random.of(files), old = model.all.get(at);
      const { descriptor } = open(at);
      const place = random.chance(0.5) ? old.length : random.below(old.length + 100);
      const bytes = random.bytes(random.chance(large) ? random.below(1 << 20) : random.below(200));
      done(put(descriptor, bytes, place));
      done(wasi.fd_close(descriptor));
      if (bytes.length > 0) model.all.set(at, changed(old, bytes, place));
    },
    resize() {
      if (files.length === 0) return;
      const at = random.of(files), old = model.all.get(at);
      const { descriptor } = open(at);
      const next = random.below(old.length * 1.5 + 5);
      done(wasi.fd_filestat_set_size(descriptor, BigInt(next)));
      done(wasi.fd_close(descriptor));
      model.all.set(at, changed(new Uint8Array(next), old.subarray(0, next), 0));
    },
    // It is written on after it was removed or moved.
    hold() {
      if (files.length === 0) return;
      const at = random.of(files);
      const { descriptor } = open(at);
      const place = model.all.get(at).length;
      const to = random.chance(0.5) ? free() : undefined;
      if (to && (model.all.has(to) || to.startsWith(`${at}/`))) { wasi.fd_close(descriptor); return; }
      if (to) { done(rename(at, to)); model.move(at, to); } else { done(path('path_unlink_file', at)); model.all.delete(at); }
      const bytes = random.bytes(20);
      done(put(descriptor, bytes, place));
      if (to) model.all.set(to, changed(model.all.get(to), bytes, place));
      done(wasi.fd_close(descriptor));
    },
    make() {
      const at = free();
      if (model.all.has(at)) return;
      done(path('path_create_directory', at));
      model.all.set(at, null);
    },
    move() {
      const from = random.of(paths), to = free();
      if (['home', 'tmp', 'home/Library', 'home/Library/Caches'].includes(from) || from === to || to.startsWith(`${from}/`)) return;
      if (model.all.has(to) && ((model.all.get(to) === null) !== (model.all.get(from) === null) || model.under(to).length > 1)) return;
      done(rename(from, to));
      model.move(from, to);
    },
    remove() {
      const at = random.of(paths);
      if (['home', 'tmp', 'home/Library', 'home/Library/Caches'].includes(at)) return;
      if (model.all.get(at) !== null) done(path('path_unlink_file', at));
      else if (model.under(at).length === 1) done(path('path_remove_directory', at));
      else {
        check(path('path_remove_directory', at) === Errno.notEmpty, `${at} is not empty`);
        return;
      }
      model.all.delete(at);
    },
    date() {
      const at = random.of(paths);
      done(setDate(at, 1 + random.below(1e9)));
    },
  };
  // More that is written than removed, for there to be something.
  kinds[random.of(['write', 'write', 'atomic', 'atomic', 'change', 'change', 'resize', 'hold', 'make', 'make', 'move', 'remove', 'date'])]();
}

/** What there is, which has to be what the model says. */
export function compare(files, model) {
  const seen = look(files);
  const expected = Object.fromEntries([...model.all].filter(([at]) => at.startsWith('home')).map(([at, bytes]) => [`/${at}`, bytes === null ? DIRECTORY : digest(bytes)]));
  for (const at of new Set([...Object.keys(seen), ...Object.keys(expected)])) check(seen[at]?.[0] === expected[at], `${at}: ${seen[at]?.[0]}, not ${expected[at]}`);
  return seen;
}
export const isSame = (a, b) => Object.keys(a).length === Object.keys(b).length && Object.entries(a).every(([at, [what, date]]) => b[at]?.[0] === what && b[at][1] === date);
