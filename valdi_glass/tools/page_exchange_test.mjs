// Files between the user and the app, and the edges of the page:
//   node --test valdi_glass/tools/page_exchange_test.mjs

import assert from 'node:assert/strict';
import { afterEach, test } from 'node:test';
import { chooseFiles, pickerPlace } from '../web/page_chooser.mjs';
import { EDGE, Edges } from '../web/page_edges.mjs';
import { FileExchange } from '../web/page_exchange.mjs';

/** The files of an app, each with the same content; `out` is how many of them are lent. */
const files = (content) => ({ out: 0, lend() { this.out += 1; return { blob: new Blob([content]), giveBack: () => { this.out -= 1; } }; } });
const refusal = (name) => () => { throw new DOMException('no', name); };
afterEach(() => { for (const name of ['showSaveFilePicker', 'showOpenFilePicker', 'showDirectoryPicker', 'document']) delete globalThis[name]; });

test('a file is saved where the user says, from where the dialog is told to begin', async () => {
  const written = [], asked = [];
  globalThis.showSaveFilePicker = async (options) => {
    asked.push(options);
    return { createWritable: async () => ({ write: async (file) => written.push(await file.text()), close: async () => {} }) };
  };
  const lender = files('content'), exchange = new FileExchange(lender);
  assert.equal(await exchange.move({ paths: ['/tmp/a/notes.txt'], id: 'notes', startIn: 'documents' }), true);
  assert.deepEqual(asked, [{ suggestedName: 'notes.txt', id: 'notes', startIn: 'documents' }]);
  assert.deepEqual(written, ['content']);
  assert.equal(lender.out, 0);
});

test('without a place it is a download, and a change of mind is told', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const links = [];
  globalThis.document = { createElement: () => { const link = { click() { links.push(link.download); } }; return link; } };
  const lender = files('x'), exchange = new FileExchange(lender);
  assert.equal(await exchange.move({ paths: ['/a.txt', '/b.txt'] }), true);
  assert.deepEqual(links, ['a.txt', 'b.txt']);
  globalThis.showSaveFilePicker = refusal('AbortError');
  assert.equal(await exchange.move({ paths: ['/a.txt'] }), false);
  // Too long after the touch.
  globalThis.showSaveFilePicker = refusal('SecurityError');
  assert.equal(await exchange.move({ paths: ['/c.txt'] }), true);
  assert.deepEqual(links, ['a.txt', 'b.txt', 'c.txt']);
  globalThis.showSaveFilePicker = refusal('NoModificationAllowedError');
  await assert.rejects(exchange.move({ paths: ['/a.txt'] }), { name: 'NoModificationAllowedError' });
  // Nobody says when a download was read: those three are not given back.
  assert.equal(lender.out, 3);
});

test('any text names a dialog', () => {
  assert.deepEqual(pickerPlace({}), {});
  assert.deepEqual(pickerPlace({ id: 'export-1' }), { id: 'export-1' });
  const { id } = pickerPlace({ id: '导出 the pictures of the whole project' });
  assert.match(id, /^[\w-]{1,32}$/);
  assert.equal(pickerPlace({ id: '导出 the pictures of the whole project' }).id, id);
  assert.notEqual(pickerPlace({ id: 'another name' }).id, id);
});

test('files are chosen from where the dialog is told to begin', async () => {
  let asked;
  globalThis.showOpenFilePicker = async (options) => { asked = options; return [{ getFile: async () => 'file' }]; };
  assert.deepEqual(await chooseFiles({ accept: '.zip,.jpg', multiple: true, id: 'in' }), ['file']);
  assert.deepEqual(asked, { multiple: true, types: [{ accept: { 'application/octet-stream': ['.zip', '.jpg'] } }], excludeAcceptAllOption: true, id: 'in' });
  globalThis.showOpenFilePicker = refusal('AbortError');
  assert.deepEqual(await chooseFiles({ id: 'in' }), []);
});

test('a finger from an edge that the app holds is not the browser\'s', async () => {
  const page = Object.assign(new EventTarget(), { innerWidth: 400, innerHeight: 800 });
  const edges = new Edges(page);
  const isTaken = (clientX, clientY) => {
    const event = Object.assign(new Event('touchstart', { cancelable: true }), { changedTouches: [{ clientX, clientY }] });
    page.dispatchEvent(event);
    return event.defaultPrevented;
  };
  assert.equal(isTaken(2, 400), false);
  const first = new AbortController(), second = new AbortController();
  const held = edges.hold({ sides: ['left'] }, { signal: first.signal });
  edges.hold({ sides: ['left', 'bottom'] }, { signal: second.signal });
  assert.deepEqual([isTaken(2, 400), isTaken(EDGE + 1, 400), isTaken(398, 400), isTaken(200, 799), isTaken(200, 2)], [true, false, false, true, false]);
  second.abort();
  assert.deepEqual([isTaken(2, 400), isTaken(200, 799)], [true, false]);
  first.abort();
  await held;
  assert.equal(isTaken(2, 400), false);
});
