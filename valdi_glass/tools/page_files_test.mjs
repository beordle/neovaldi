// What a WASI program finds in valdi_glass/web/page_files.mjs.
//   node --test valdi_glass/tools/page_files_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { MemoryFiles } from '../web/page_files.mjs';

const Errno = { ok: 0, badDescriptor: 8, exists: 20, invalid: 28, isDirectory: 31, noEntry: 44, notDirectory: 54, notEmpty: 55 };

/** The calls as a program makes them: everything through its memory. */
function program(files = new MemoryFiles()) {
  const memory = { buffer: new ArrayBuffer(65536) };
  const wasi = files.wasi(() => memory);
  const view = () => new DataView(memory.buffer);
  const put = (content, at = 1024) => { new Uint8Array(memory.buffer).set(content, at); return [at, content.length]; };
  const text = (value, at) => put(new TextEncoder().encode(value), at);
  const vector = (at, size) => { view().setUint32(0, at, true); view().setUint32(4, size, true); return [0, 1]; };
  return {
    files, wasi,
    open(path, how = 0, flags = 0) {
      const error = wasi.path_open(3, 1, ...text(path), how, 0n, 0n, flags, 16);
      return error ? { error } : { descriptor: view().getUint32(16, true) };
    },
    write(descriptor, value) { return wasi.fd_write(descriptor, ...vector(...text(value)), 16); },
    read(descriptor, size) {
      const error = wasi.fd_read(descriptor, ...vector(2048, size), 16);
      return error || new TextDecoder().decode(new Uint8Array(memory.buffer, 2048, view().getUint32(16, true)));
    },
    seek(descriptor, offset, from) { return wasi.fd_seek(descriptor, BigInt(offset), from, 16) || Number(view().getBigUint64(16, true)); },
    stat(path) {
      const error = wasi.path_filestat_get(3, 0, ...text(path), 128);
      return error ? { error } : { type: view().getUint8(144), size: Number(view().getBigUint64(160, true)) };
    },
    list(descriptor, room) {
      const names = [];
      for (let cookie = 0n; ;) {
        assert.equal(wasi.fd_readdir(descriptor, 4096, room, cookie, 16), 0);
        const used = view().getUint32(16, true);
        let at = 0;
        while (at + 24 <= used) {
          const size = view().getUint32(4096 + at + 16, true);
          if (at + 24 + size > used) break;
          names.push(new TextDecoder().decode(new Uint8Array(memory.buffer, 4096 + at + 24, size)));
          cookie = view().getBigUint64(4096 + at, true);
          at += 24 + size;
        }
        if (used < room) return names;
      }
    },
    path: (name, value, ...rest) => wasi[name](3, ...text(value), ...rest),
    rename: (from, to) => wasi.path_rename(3, ...text(from), 3, ...text(to, 1500)),
  };
}

test('writes, seeks, reads and appends', () => {
  const p = program();
  assert.deepEqual(p.open('tmp/a'), { error: Errno.noEntry });
  const { descriptor } = p.open('tmp/a', 1);
  p.write(descriptor, 'hello');
  p.write(descriptor, ' world');
  assert.equal(p.seek(descriptor, -5, 2), 6);
  assert.equal(p.read(descriptor, 100), 'world');
  assert.equal(p.read(descriptor, 100), '');
  assert.equal(p.seek(descriptor, -1, 0), Errno.invalid);
  assert.equal(p.wasi.fd_close(descriptor), 0);
  assert.equal(p.read(descriptor, 1), Errno.badDescriptor);
  const more = p.open('tmp/a', 0, 1).descriptor;
  p.write(more, '!');
  assert.equal(new TextDecoder().decode(p.files.read('/tmp/a')), 'hello world!');
  assert.deepEqual(p.open('tmp/a', 1 | 4), { error: Errno.exists });
  p.open('tmp/a', 8);
  assert.deepEqual(p.stat('tmp/a'), { type: 4, size: 0 });
});

test('what is cut off comes back as zeros', () => {
  const p = program();
  const { descriptor } = p.open('tmp/a', 1);
  p.write(descriptor, 'abcdef');
  p.wasi.fd_filestat_set_size(descriptor, 2n);
  p.wasi.fd_filestat_set_size(descriptor, 4n);
  assert.deepEqual([...p.files.read('/tmp/a')], [97, 98, 0, 0]);
});

test('lists a directory in parts of any size', () => {
  const p = program();
  p.path('path_create_directory', 'tmp/d');
  const names = Array.from({ length: 30 }, (_, i) => `file ${'x'.repeat(i)}`);
  names.forEach((name) => p.files.write(`/tmp/d/${name}`, new Uint8Array(1)));
  const { descriptor } = p.open('tmp/d', 2);
  for (const room of [60, 100, 333, 10000]) assert.deepEqual(p.list(descriptor, room), ['.', '..', ...names]);
});

test('directories are made, moved and removed as on a disk', () => {
  const p = program();
  assert.equal(p.path('path_create_directory', 'a'), 0);
  assert.equal(p.path('path_create_directory', 'a'), Errno.exists);
  assert.equal(p.path('path_create_directory', 'b/c'), Errno.noEntry);
  p.files.write('/a/f', new Uint8Array(3));
  assert.equal(p.path('path_remove_directory', 'a'), Errno.notEmpty);
  assert.equal(p.path('path_unlink_file', 'a'), Errno.isDirectory);
  assert.equal(p.path('path_create_directory', 'a/f/g'), Errno.notDirectory);
  assert.equal(p.rename('a', 'a/b'), Errno.invalid);
  assert.equal(p.rename('a', 'b'), 0);
  assert.deepEqual(p.stat('b/../b/./f'), { type: 4, size: 3 });
  assert.equal(p.stat('a').error, Errno.noEntry);
  assert.equal(p.path('path_unlink_file', 'b/f'), 0);
  assert.equal(p.path('path_remove_directory', 'b'), 0);
});

test('what is in a directory can be taken over by the next page', () => {
  const files = new MemoryFiles();
  files.write('/home/a.txt', new Uint8Array([1]));
  files.write('/home/deep/b.txt', new Uint8Array([2]));
  files.makeDirectory('/home/empty');
  files.write('/tmp/c.txt', new Uint8Array([3]));
  assert.deepEqual(files.list('/home').sort(), ['/home/a.txt', '/home/deep/b.txt']);
});

test('a provided file is made once, when it is first asked for', () => {
  const files = new MemoryFiles();
  let made = 0;
  files.provide('/usr/a', () => { made += 1; return new Uint8Array([1, 2]); });
  assert.deepEqual(files.list('/usr'), ['/usr/a']);
  assert.equal(made, 0);
  assert.deepEqual([...files.read('/usr/a')], [1, 2]);
  files.read('/usr/a');
  assert.equal(made, 1);
});
