// The files of an app that stay from one page to the next: valdi_glass/web/page_kept_files.mjs and page_files_store.mjs, on a disk that
// can end in the middle of anything.
//   node --test valdi_glass/tools/page_kept_files_test.mjs          KEEP_SEEDS=2000 for more of the random ones
import assert from 'node:assert/strict';
import test from 'node:test';
import { MemoryFiles } from '../web/page_files.mjs';
import { decodeChange, KeptFiles, Ranges } from '../web/page_kept_files.mjs';
import { FileStore, readContents } from '../web/page_files_store.mjs';
import { act, compare, isSame, look, Model, PLACE, randomFrom } from './files_model.mjs';
import { Errno, program } from './wasi_program.mjs';

const SEEDS = Number(process.env.KEEP_SEEDS ?? 200);

class Killed extends Error {}

/** A folder of the browser's file system. It ends at a step, `endsAt`, in the middle of what that writes; `quota` is what it has room for. */
class Disk {
  files = new Map();
  open = new Set();
  steps = 0;
  endsAt = Infinity;
  quota = Infinity;
  get used() { return [...this.files.values()].reduce((sum, { bytes }) => sum + bytes.length, 0); }
  step() {
    if (this.steps > this.endsAt) throw new Killed();
    this.steps += 1;
    return this.steps > this.endsAt;
  }
  folder() {
    const disk = this;
    const end = () => { throw new Killed(); };
    return {
      names: async () => [...disk.files.keys()],
      async open(name) {
        if (disk.step()) end();
        assert(!disk.open.has(name), `${name} is written by two`);
        if (!disk.files.has(name)) disk.files.set(name, { bytes: new Uint8Array(0), safe: new Uint8Array(0) });
        const file = disk.files.get(name);
        disk.open.add(name);
        return {
          getSize: () => file.bytes.length,
          read(into, { at }) { const part = file.bytes.subarray(at, at + into.length); into.set(part); return part.length; },
          write(bytes, { at }) {
            const ends = disk.step();
            const part = ends ? bytes.subarray(0, bytes.length >> 1) : bytes;
            if (disk.used + Math.max(0, at + part.length - file.bytes.length) > disk.quota) throw new DOMException('Full', 'QuotaExceededError');
            const next = new Uint8Array(Math.max(file.bytes.length, at + part.length));
            next.set(file.bytes);
            next.set(part, at);
            file.bytes = next;
            if (ends) end();
            return bytes.length;
          },
          truncate(size) { if (disk.step()) end(); const next = new Uint8Array(size); next.set(file.bytes.subarray(0, size)); file.bytes = next; },
          flush() { if (disk.step()) end(); file.safe = file.bytes; },
          close() { disk.open.delete(name); },
        };
      },
      async file(name) {
        if (!disk.files.has(name)) throw new DOMException(name, 'NotFoundError');
        const { bytes } = disk.files.get(name);
        return { bytes, size: bytes.length, isThere: () => disk.files.get(name)?.bytes === bytes, arrayBuffer: async () => bytes.slice().buffer, slice: (from, to) => new Blob([bytes.subarray(from, to)]) };
      },
      async remove(name) { if (disk.step()) end(); assert(!disk.open.has(name)); disk.files.delete(name); },
    };
  }
  /** The computer loses its power as well: of what was not flushed, some is there and some is not. */
  losePower(random) {
    for (const file of this.files.values()) {
      if (file.safe === file.bytes || !random.chance(0.7)) continue;
      // It is shorter, or as long as it was with nothing in a part of it.
      const isWhole = random.chance(0.5);
      const bytes = file.bytes.slice(0, isWhole ? file.bytes.length : Math.max(file.safe.length, random.below(file.bytes.length + 1)));
      if (isWhole && bytes.length > file.safe.length) bytes.fill(0, file.safe.length + random.below(bytes.length - file.safe.length));
      bytes.set(file.safe.subarray(0, bytes.length));
      if (file.bytes.length >= file.safe.length) file.bytes = bytes;
    }
  }
}

/** One page of the app with its worker. */
class Page {
  static async open(disk, storage, most) {
    const page = new Page();
    Object.assign(page, { disk, storage, files: new MemoryFiles(), notes: [], waiting: [], errors: [] });
    const left = storage.get('tail');
    page.store = await FileStore.open(disk.folder(), left && decodeChange(left), most);
    storage.delete('tail');
    page.kept = new KeptFiles(page.files, {
      ...PLACE,
      notify: (what) => page.notes.push(what),
      tail: { set: (text) => storage.set('tail', text), remove: () => storage.delete('tail') },
      post: (message) => page.waiting.push(message),
      readFile(file, from, length) {
        assert(file.isThere(), 'a pack was removed or written while a page reads it');
        return file.bytes.slice(from, from + length);
      },
    }, { ...await page.store.contents(), sequence: page.store.sequence, room: disk.quota - disk.used, isReadOnly: false });
    page.program = program(page.files, 8 << 20);
    return page;
  }
  /** The worker does the next thing that it was told. False if there is none. */
  async work() {
    const message = this.waiting.shift();
    if (!message) return false;
    if (message.leave) { this.store.close(); return true; }
    let answer;
    try {
      answer = { ...await this.store.change(message.change), sequence: this.store.sequence, room: this.disk.quota - this.disk.used };
    } catch (error) {
      if (error instanceof Killed) throw error;
      answer = { failed: { name: error.name, message: error.message } };
    }
    this.kept.answer(answer);
    return true;
  }
  async rest() {
    do for (let turn = 0; turn < 5; turn++) await null; while (await this.work());
  }
  close() { this.disk.open.clear(); this.disk.endsAt = Infinity; this.disk.steps = 0; }
}

/** Sessions of an app, one after the other, each ended at any moment. */
async function live(seed, { most, large, sessions, turns }) {
  const random = randomFrom(seed);
  const disk = new Disk(), storage = new Map();
  /** What the next page may find: what was kept for certain, and each state since. */
  let possible;
  for (let session = 0; session < sessions; session++) {
    const page = await Page.open(disk, storage, most);
    // The folders themselves are new, with new dates, until they were kept once.
    if (session === 0) await page.rest();
    const found = look(page.files);
    if (possible) {
      assert(possible.some((state) => isSame(found, state)), `The files are as they never were (seed ${seed}, page ${session})`);
    }
    const model = Model.of(page.files);
    // The page writes its own first change.
    possible = [found];
    const states = () => { possible.push(compare(page.files, model)); };
    disk.steps = 0;
    disk.endsAt = random.chance(0.6) ? random.below(turns * 6) : Infinity;
    let isKilled = false;
    try {
      for (let turn = 0; turn < turns; turn++) {
        for (let left = 1 + random.below(3); left > 0; left--) act(random, model, page.program, large);
        states();
        await null;
        if (random.chance(0.1)) {
          await page.rest();
          assert(page.kept.isKept);
          possible = [possible.at(-1)];
        } else if (random.chance(0.6)) await page.work();
      }
    } catch (error) {
      if (!(error instanceof Killed)) throw error;
      isKilled = true;
    }
    await null;
    // A page that is closed says so, but for one that crashed.
    if (random.chance(0.5)) {
      if (page.kept.leaveTail()) possible = [possible.at(-1)];
    } else if (isKilled && random.chance(0.5)) disk.losePower(random);
    page.close();
  }
}

test('whenever a page ends, the next one finds the files as they were at one moment, and none that was kept is lost', async () => {
  for (let seed = 1; seed <= SEEDS; seed++) {
    try { await live(seed, { most: 4000, large: 0, sessions: 5, turns: 25 }); } catch (error) { error.message = `seed ${seed}: ${error.message}`; throw error; }
  }
});
test('also with files that are large', async () => {
  for (let seed = 1; seed <= SEEDS / 20; seed++) {
    try { await live(seed, { large: 0.3, sessions: 3, turns: 8 }); } catch (error) { error.message = `seed ${seed}: ${error.message}`; throw error; }
  }
});

test('a kept file that is removed is there for whoever has it open, until they close it', async () => {
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage, 1000);
  page.files.write('/home/a', new Uint8Array(5000).fill(4));
  await page.rest();
  page.close();
  page = await Page.open(disk, storage, 1000);
  const { descriptor } = page.program.open('home/a');
  assert.equal(page.program.path('path_unlink_file', 'home/a'), 0);
  await page.rest();
  assert.equal(page.program.get(descriptor, 4000, 2000).length, 1000);
  assert.equal(page.program.wasi.fd_close(descriptor), 0);
  assert.equal([...disk.files.keys()].filter((name) => name.startsWith('pack')).length, 1);
  await page.rest();
  assert.equal([...disk.files.keys()].filter((name) => name.startsWith('pack')).length, 0);
});

test('a full disk is told of, and what is removed makes room', async () => {
  const disk = new Disk(), storage = new Map();
  disk.quota = 2 << 20;
  let page = await Page.open(disk, storage, 100000);
  await page.rest();
  const { program: app } = page;
  const { descriptor } = app.open('home/a', 1);
  assert.equal(app.put(descriptor, new Uint8Array(500000).fill(1), 0), 0);
  await page.rest();
  // Its own room says so at once.
  assert.equal(app.put(descriptor, new Uint8Array(2000000), 0), Errno.noSpace);
  // The browser gives less than it said.
  disk.quota = disk.used + 1000;
  const more = app.open('home/b', 1).descriptor;
  assert.equal(app.put(more, new Uint8Array(300000).fill(2), 0), 0);
  await page.rest();
  assert.deepEqual(page.notes, ['full']);
  // It is there for whoever has it open.
  assert.equal(app.put(more, new Uint8Array(1), 0), Errno.noSpace);
  // What there is of a file is not given up for what cannot be written.
  assert.deepEqual(app.open('home/a', 8), { error: Errno.noSpace });
  assert.equal(app.stat('home/a').size, 500000);
  assert.equal(app.path('path_unlink_file', 'home/a'), 0);
  assert.equal(app.path('path_unlink_file', 'home/b'), 0);
  await page.rest();
  assert(disk.used > 500000);
  assert.equal(app.wasi.fd_close(descriptor), 0);
  await page.rest();
  assert(disk.used < 300000);
  assert.deepEqual(page.notes, ['full', undefined]);
  assert.equal(app.put(app.open('home/c', 1).descriptor, new Uint8Array(100000).fill(3), 0), 0);
  await page.rest();
  page.close();
  page = await Page.open(disk, storage, 100000);
  assert.deepEqual(page.files.list('/home'), ['/home/c']);
});

test('a page that only reads changes nothing but its caches and /tmp', async () => {
  const disk = new Disk(), storage = new Map();
  const first = await Page.open(disk, storage);
  first.files.write('/home/a', new Uint8Array([1, 2]));
  await first.rest();
  const files = new MemoryFiles();
  const posted = [];
  new KeptFiles(files, { ...PLACE, post: (message) => posted.push(message), tail: {} }, { ...await readContents(disk.folder()), isReadOnly: true });
  const app = program(files);
  assert.deepEqual([...files.read('/home/a')], [1, 2]);
  for (const error of [app.open('home/a').error, app.open('home/new', 1).error, app.path('path_unlink_file', 'home/a'), app.path('path_create_directory', 'home/d'), app.rename('home/a', 'tmp/a')]) assert.equal(error, Errno.readOnly);
  app.write(app.open('home/Library/Caches/x', 1).descriptor, 'x');
  app.write(app.open('tmp/x', 1).descriptor, 'x');
  await null;
  assert.deepEqual(posted, []);
  // The other one lets go of them when it is asked, with all that it has.
  first.files.write('/home/b', new Uint8Array([3]));
  first.kept.giveUp();
  await first.rest();
  assert.deepEqual(first.notes, ['elsewhere']);
  assert.equal(first.program.open('home/b').error, Errno.readOnly);
  const next = await Page.open(disk, storage);
  assert.deepEqual([...next.files.read('/home/b')], [3]);
});

test('what is written over and over takes no more room, and large files are gone at once', async () => {
  const disk = new Disk(), storage = new Map();
  const page = await Page.open(disk, storage, 100000);
  for (let i = 0; i < 2000; i++) {
    page.files.write('/home/settings', new Uint8Array(1000).fill(i));
    await page.rest();
  }
  assert(disk.used < 1 << 20, `${disk.used}`);
  page.files.write('/home/film', new Uint8Array(5 << 20).fill(7));
  await page.rest();
  assert(disk.used > 5 << 20);
  assert.equal(page.files.read('/home/film')[5000000], 7);
  page.files.remove('/home/film');
  await page.rest();
  await null;
  page.files.write('/home/settings', new Uint8Array(1000));
  await page.rest();
  assert(disk.used < 1 << 20, `${disk.used}`);
});

test('parts of a file add up', () => {
  const random = randomFrom(5);
  for (let round = 0; round < 200; round++) {
    const ranges = new Ranges(), expected = new Uint8Array(300);
    for (let i = 0; i < 20; i++) { const from = random.below(250), to = from + random.below(40); ranges.add(from, to); expected.fill(1, from, to); }
    const seen = new Uint8Array(300);
    for (const [from, to] of ranges.list) { assert(from < to); assert.equal(seen[from], 0); seen.fill(1, from, to); }
    assert.deepEqual(seen, expected);
  }
});
