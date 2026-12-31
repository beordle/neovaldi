// The files of an app that stay from one page to the next: valdi_glass/web/page_kept_files.mjs and page_files_store.mjs, on a disk that
// can end in the middle of anything.
//   node --test valdi_glass/tools/page_kept_files_test.mjs          KEEP_SEEDS=2000 for more of the random ones
import assert from 'node:assert/strict';
import test from 'node:test';
import { Failure, MemoryFiles } from '../web/page_files.mjs';
import { KeptFiles, Ranges } from '../web/page_kept_files.mjs';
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
  /** What a full one says that it has, if that is not so. */
  claims;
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
  static async open(disk, storage, most, { emptiesCaches, mayWait } = {}) {
    const page = new Page();
    Object.assign(page, { disk, storage, files: new MemoryFiles(), notes: [], waiting: [], errors: [] });
    page.store = await FileStore.open(disk.folder(), most);
    page.kept = new KeptFiles(page.files, {
      ...PLACE, emptiesCaches, mayWait,
      notify: (what) => page.notes.push(what),
      tail: { get: () => storage.get('tail'), set: (text) => storage.set('tail', text), remove: () => storage.delete('tail') },
      post: (message) => page.waiting.push(message),
      readFile(file, from, length) {
        if (page.readsNothing) throw new Failure(Errno.inputOutput);
        assert(file.isThere(), 'a pack was removed or written while a page reads it');
        return file.bytes.slice(from, from + length);
      },
    }, { ...await page.store.contents(), sequence: page.store.sequence, covered: page.store.covered, room: disk.quota - disk.used, isReadOnly: false });
    page.program = program(page.files, 8 << 20);
    return page;
  }
  /** The worker does the next thing that it was told. False if there is none. */
  async work() {
    const message = this.waiting.shift();
    if (!message) return false;
    if (message.stays) return true;
    if (message.leave) { this.store.close(); return true; }
    if (message.measure) { this.kept.measured(this.disk.quota - this.disk.used); return true; }
    let answer;
    try {
      answer = { ...await this.store.change(message.change), sequence: this.store.sequence, room: this.disk.quota - this.disk.used };
    } catch (error) {
      if (error instanceof Killed) throw error;
      answer = { failed: { name: error.name, message: error.message }, room: this.disk.claims ?? this.disk.quota - this.disk.used };
    }
    this.kept.answer(answer);
    // A browser that never says how little there is.
    if (this.disk.isOverstated) this.kept.room = Infinity;
    return true;
  }
  async rest() {
    do for (let turn = 0; turn < 5; turn++) await null; while (await this.work());
  }
  close() { clearTimeout(this.kept.again); this.disk.open.clear(); this.disk.endsAt = Infinity; this.disk.steps = 0; }
}

/** Sessions of an app, one after the other, each ended at any moment. */
async function live(seed, { most, large, sessions, turns, isFull }) {
  const random = randomFrom(seed);
  const disk = new Disk(), storage = new Map();
  disk.isOverstated = true;
  const withoutCaches = (state) => Object.fromEntries(Object.entries(state).filter(([path]) => !path.startsWith(PLACE.caches)));
  /** What the next page may find: what was kept for certain, and each state since. */
  let possible;
  /** Caches were emptied, which counts only once that is kept. */
  let isLoose = false;
  for (let session = 0; session < sessions; session++) {
    const emptiesCaches = isFull && session > 0 && random.chance(0.3);
    const page = await Page.open(disk, storage, most, { emptiesCaches });
    page.kept.room = Infinity;
    // The folders themselves are new, with new dates, until they were kept once.
    if (session === 0) await page.rest();
    const found = look(page.files);
    if (possible) {
      isLoose ||= emptiesCaches;
      const isIt = isLoose ? (state) => isSame(withoutCaches(found), withoutCaches(state)) : (state) => isSame(found, state);
      if (emptiesCaches) assert.equal(page.files.list(PLACE.caches).length, 0);
      assert(possible.some(isIt), `The files are as they never were (seed ${seed}, page ${session})`);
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
        // Somebody else fills the disk, and frees it.
        if (isFull && random.chance(0.2)) disk.quota = disk.quota === Infinity ? disk.used + random.below(5000) : Infinity;
        // The page is hidden for a while.
        if (random.chance(0.1) && page.kept.leaveTail()) possible = [possible.at(-1)];
        if (random.chance(0.1)) {
          await page.rest();
          assert(isFull || page.kept.isKept);
          if (page.kept.isKept) [possible, isLoose] = [[possible.at(-1)], false];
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
test('also while the disk is full, for as long as that is', async () => {
  for (let seed = 1; seed <= SEEDS; seed++) {
    try { await live(seed, { most: 4000, large: 0, sessions: 8, turns: 25, isFull: true }); } catch (error) { error.message = `seed ${seed}: ${error.message}`; throw error; }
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

test('what found no room makes some for what comes at once after it is removed', async () => {
  for (const claims of [undefined, Infinity]) {
    const disk = new Disk(), page = await Page.open(disk, new Map()), { program: app } = page;
    const save = (path, size) => {
      const { descriptor } = app.open(`${path}.new`, 1);
      const error = app.put(descriptor, new Uint8Array(size).fill(1), 0) || app.rename(`${path}.new`, path);
      app.wasi.fd_close(descriptor);
      if (error) app.path('path_unlink_file', `${path}.new`);
      return error;
    };
    assert.equal(save('home/project', 1000), 0);
    await page.rest();
    disk.quota = disk.used + 100000;
    disk.claims = claims;
    page.kept.room = Infinity;
    assert.equal(save('home/model', 300000), 0);
    await page.rest();
    assert.deepEqual(page.notes, ['full']);
    assert.equal(save('home/project', 2000), Errno.noSpace);
    assert.equal(app.path('path_unlink_file', 'home/model'), 0);
    assert.equal(save('home/project', 2000), 0);
    await page.rest();
    assert.deepEqual([page.notes, page.kept.isKept], [['full', undefined], true]);
  }
});

test('room that is made elsewhere is found by whoever tries it again', async () => {
  const disk = new Disk();
  disk.quota = 1 << 20;
  const page = await Page.open(disk, new Map());
  const { descriptor } = page.program.open('home/a', 1), contents = new Uint8Array(2 << 20);
  assert.equal(page.program.put(descriptor, contents, 0), Errno.noSpace);
  disk.quota = 8 << 20;
  await page.rest();
  assert.equal(page.program.put(descriptor, contents, 0), 0);
  await page.rest();
  assert(page.kept.isKept);
});
test('what found no room is there on the next page, which says so and keeps it once there is room', async () => {
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage, 100000);
  page.files.write('/home/note', new Uint8Array(10).fill(1));
  page.files.write('/home/Library/Caches/c', new Uint8Array(600000));
  await page.rest();
  disk.quota = disk.used + 1000;
  page.kept.room = Infinity;
  page.files.write('/home/note', new Uint8Array(300000).fill(2));
  await page.rest();
  assert.deepEqual(page.notes, ['full']);
  assert(page.kept.leaveTail());
  page.close();
  // Nothing is lost while nothing can be done.
  for (let again = 0; again < 3; again++) {
    page = await Page.open(disk, storage, 100000);
    await page.rest();
    assert.equal(page.files.read('/home/note').length, 300000);
    assert.deepEqual(page.notes, ['full']);
    page.close();
  }
  // Before the app starts, its caches make room.
  page = await Page.open(disk, storage, 100000, { emptiesCaches: true });
  await page.rest();
  assert(page.kept.isKept);
  assert.deepEqual([page.notes, storage.size], [[], 0]);
  page.close();
  page = await Page.open(disk, storage, 100000);
  assert.deepEqual(page.files.list('/home'), ['/home/note']);
  assert.equal(page.files.read('/home/note')[299999], 2);
});

test('what was put away may have turned folders inside out', async () => {
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage);
  page.files.write('/home/a/b/one', new Uint8Array([1]));
  page.files.write('/home/a/two', new Uint8Array([2]));
  await page.rest();
  for (const [from, to] of [['home/a/b', 'home/b'], ['home/a', 'home/b/a'], ['home/b/one', 'home/b/a/one'], ['home/b/a/two', 'home/b/two']]) assert.equal(page.program.rename(from, to), 0);
  assert(page.kept.leaveTail());
  page.close();
  for (let again = 0; again < 2; again++) {
    page = await Page.open(disk, storage);
    assert.deepEqual(page.files.list('/home').sort(), ['/home/b/a/one', '/home/b/two']);
    assert.deepEqual([...page.files.read('/home/b/a/one'), ...page.files.read('/home/b/two')], [1, 2]);
    await page.rest();
    page.close();
  }
});

test('an app that starts for the first time on a full disk is told, and has its files once there is room', async () => {
  const disk = new Disk(), storage = new Map();
  disk.quota = 0;
  const page = await Page.open(disk, storage);
  await page.rest();
  assert.deepEqual(page.notes, ['full']);
  assert.equal(page.program.put(page.program.open('home/a', 1).descriptor, new Uint8Array(1000), 0), Errno.noSpace);
  assert.equal(page.program.put(page.program.open('tmp/a', 1).descriptor, new Uint8Array(1000), 0), 0);
  disk.quota = Infinity;
  page.files.write('/home/b', new Uint8Array(1000));
  await page.rest();
  assert.deepEqual(page.notes, ['full', undefined]);
  page.close();
  assert.deepEqual((await Page.open(disk, storage)).files.list('/home'), ['/home/a', '/home/b']);
});

test('nothing is taken for which there is no room, however it comes, with all that is not kept yet', async () => {
  const disk = new Disk(), storage = new Map();
  disk.quota = 2 << 20;
  const page = await Page.open(disk, storage);
  await page.rest();
  const { program: app } = page;
  const put = (path, size, at = 0) => {
    const { descriptor } = app.open(path, 1);
    const error = app.put(descriptor, new Uint8Array(size).fill(1), at);
    app.wasi.fd_close(descriptor);
    return error;
  };
  // Many files in one go.
  assert.deepEqual([1, 2, 3].map((name) => put(`home/${name}`, 1000000)), [0, Errno.noSpace, Errno.noSpace]);
  // One that comes from elsewhere, alone or in a folder.
  app.path('path_create_directory', 'tmp/d');
  assert.equal(put('tmp/d/film', 5000000), 0);
  assert.equal(app.rename('tmp/d/film', 'home/film'), Errno.noSpace);
  assert.equal(app.rename('tmp/d', 'home/d'), Errno.noSpace);
  assert.equal(app.stat('tmp/d/film').size, 5000000);
  // One that is made longer.
  const { descriptor } = app.open('home/1');
  assert.equal(app.wasi.fd_filestat_set_size(descriptor, 10000000n), Errno.noSpace);
  assert.equal(app.put(descriptor, new Uint8Array(10), 5000000), Errno.noSpace);
  assert.equal(app.stat('home/1').size, 1000000);
  // What is written again before it is kept takes nothing more, and what is moved about nothing at all.
  assert.equal(put('home/1', 1000000), 0);
  assert.equal(app.rename('home/1', 'home/one'), 0);
  assert.equal(app.rename('home/one', 'tmp/one'), 0);
  assert.equal(app.rename('tmp/one', 'home/one'), 0);
  // While that is on its way, and when it has come.
  await null;
  assert.equal(put('home/more', 500000), 0);
  assert.equal(put('home/yet', 800000), Errno.noSpace);
  await page.rest();
  assert.deepEqual(page.notes, []);
  assert(page.kept.isKept);
  assert.equal(put('home/yet', 800000), Errno.noSpace);
  assert.equal(put('home/last', 200000), 0);
  await page.rest();
  assert.deepEqual(page.notes, []);
});

test('a few bytes here and there in a large file are not all of it', async () => {
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage);
  page.files.write('/home/base', new Uint8Array(60000000).fill(3));
  await page.rest();
  page.close();
  page = await Page.open(disk, storage);
  await page.rest();
  const { descriptor } = page.program.open('home/base');
  for (const count of [65, 900]) {
    for (let i = 0; i < count; i++) assert.equal(page.program.put(descriptor, new Uint8Array([i + 1]), i * 60000 + 5), 0);
    await null;
    const sent = page.waiting.reduce((sum, { change }) => sum + change.rows.reduce((all, { ranges = [] }) => all + ranges.reduce((size, [, bytes]) => size + bytes.length, 0), 0), 0);
    assert.equal(sent, count);
    const before = disk.used;
    await page.rest();
    assert(disk.used - before < 100000, `${disk.used - before}`);
  }
  assert.deepEqual([...page.program.get(descriptor, 60005, 2)], [2, 3]);
});

test('a last save that is too large to be put away leaves what was put away before', async () => {
  const disk = new Disk(), storage = new Map();
  const page = await Page.open(disk, storage);
  await page.rest();
  page.files.write('/home/typed', new Uint8Array(100));
  assert(page.kept.leaveTail());
  page.files.write('/home/big', new Uint8Array(5 << 20));
  assert(!page.kept.leaveTail());
  page.close();
  assert.deepEqual((await Page.open(disk, storage)).files.list('/home'), ['/home/typed']);
});

test('a file that cannot be read keeps no other from being kept, and the user is told once', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage, 1000);
  page.files.write('/home/large', new Uint8Array(5000).fill(6));
  await page.rest();
  page.close();
  page = await Page.open(disk, storage, 1000);
  await page.rest();
  // It is written anew then.
  page.program.rename('home/large', 'tmp/large');
  await page.rest();
  page.readsNothing = true;
  page.program.rename('tmp/large', 'home/large');
  page.files.write('/home/other', new Uint8Array([1]));
  await page.rest();
  assert.deepEqual([page.notes, page.kept.isKept], [['failed'], false]);
  assert.deepEqual((await readContents(disk.folder())).rows.map(({ n }) => n).filter((name) => ['large', 'other'].includes(name)), ['other']);
  t.mock.timers.tick(30000);
  await page.rest();
  assert.deepEqual(page.notes, ['failed']);
  page.readsNothing = false;
  t.mock.timers.tick(30000);
  await page.rest();
  assert.deepEqual([page.notes, page.kept.isKept], [['failed', undefined], true]);
  page.close();
  assert.equal((await Page.open(disk, storage)).files.read('/home/large')[4999], 6);
});

test('the user is told of a full disk once, however often it is tried', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const disk = new Disk(), page = await Page.open(disk, new Map());
  await page.rest();
  disk.quota = disk.used;
  page.kept.room = Infinity;
  page.files.write('/home/a', new Uint8Array(1000000));
  for (let i = 0; i < 3; i++) {
    await page.rest();
    t.mock.timers.tick(30000);
  }
  assert.deepEqual(page.notes, ['full']);
  disk.quota = Infinity;
  t.mock.timers.tick(30000);
  await page.rest();
  assert.deepEqual(page.notes, ['full', undefined]);
});

test('where a page may not wait, what it wrote stays in its memory', async () => {
  const disk = new Disk(), page = await Page.open(disk, new Map(), 1000, { mayWait: false });
  page.readsNothing = true;
  page.files.write('/home/large', new Uint8Array(5000).fill(7));
  await page.rest();
  assert(page.kept.isKept);
  assert.equal(page.files.read('/home/large')[4999], 7);
});

test('what was lent can be read until it is given back', async () => {
  const disk = new Disk(), storage = new Map();
  let page = await Page.open(disk, storage, 1000);
  page.files.write('/home/film', new Uint8Array(5000).fill(8));
  await page.rest();
  page.close();
  page = await Page.open(disk, storage, 1000);
  await page.rest();
  const packs = () => [...disk.files.keys()].filter((name) => name.startsWith('pack')).length;
  const [one, two] = [page.files.lend('/home/film'), page.files.lend('/home/film')];
  page.files.remove('/home/film');
  await page.rest();
  one.giveBack();
  one.giveBack();
  await page.rest();
  assert.equal(packs(), 1);
  assert.deepEqual([(await two.blob.arrayBuffer()).byteLength], [5000]);
  two.giveBack();
  await page.rest();
  assert.equal(packs(), 0);
});

test('a page that has not kept all does not let go of the files, unless the next one finds it', async () => {
  for (const [size, isLeft] of [[1000000, true], [5 << 20, false]]) {
    const disk = new Disk(), storage = new Map(), page = await Page.open(disk, storage);
    await page.rest();
    disk.quota = disk.used;
    page.kept.room = Infinity;
    page.files.write('/home/a', new Uint8Array(size));
    page.kept.giveUp();
    const said = [];
    for (let turn = 0; turn < 5; turn++) {
      await null;
      said.push(...page.waiting.filter(({ leave, stays }) => leave || stays).map(({ leave }) => leave === true));
      await page.work();
    }
    assert.deepEqual([...new Set(said)], [isLeft]);
    assert.equal(page.kept.isReadOnly, isLeft);
    if (!isLeft) continue;
    page.close();
    assert.deepEqual((await Page.open(disk, storage)).files.list('/home'), ['/home/a']);
  }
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
  // What the page itself has to say to the app is there all the same.
  files.place('/home/Library/Preferences/of the page', new Uint8Array([7]));
  assert.deepEqual([...files.read('/home/Library/Preferences/of the page')], [7]);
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
    const from = random.below(200), to = from + random.below(100);
    assert.equal(ranges.missing(from, to), expected.slice(from, to).filter((is) => !is).length);
  }
  // Of very many, none is lost, and what lies far apart stays so.
  const many = new Ranges();
  for (let i = 0; i < 3000; i++) many.add(i * 10 + (i > 1500 ? 1e9 : 0), i * 10 + 1 + (i > 1500 ? 1e9 : 0));
  assert(many.list.length <= 1024 && many.size(Infinity) < 40000);
  assert.equal(many.missing(1500 * 10, 1500 * 10 + 1) + many.missing(29990 + 1e9, 29991 + 1e9), 0);
});
