// What a WASI program finds in valdi_glass/web/page_files.mjs.
//   node --test valdi_glass/tools/page_files_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { MemoryFiles } from '../web/page_files.mjs';
import { Errno, program } from './wasi_program.mjs';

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
