// Who tells the user of what becomes of the app's files.
//   node --test valdi_glass/tools/page_file_notices_test.mjs

import assert from 'node:assert/strict';
import { test } from 'node:test';

const { FileNotices } = await import('../web/page_file_notices.mjs');

function start() {
  const said = [], heard = [], own = { full: (isSo) => heard.push(isSo) };
  const notice = { show: ({ en }, buttons) => said.push([en, ...buttons.map((button) => button.en)].join(' | ')), hide: () => { if (said.at(-1)) said.push(''); } };
  return { said, heard, own, notices: new FileNotices({ takeOver: () => {}, notice }) };
}

test('the page says it where the app does not, until it is over', () => {
  const { said, notices } = start();
  notices.leaveTo({});
  notices.tell('full');
  notices.tell('elsewhere');
  notices.tell(undefined);
  assert.deepEqual(said, ['Storage is full. The latest changes are not saved yet. | OK',
    'This app is open in another page. Changes made here are not saved. | Use Here | OK', '']);
});

test('what the app says itself it hears, and the page only says the rest', () => {
  const { said, heard, own, notices } = start();
  notices.leaveTo(own);
  notices.tell('full');
  assert.deepEqual([said, heard], [[], [true]]);
  notices.tell(undefined);
  assert.deepEqual([said, heard], [[], [true, false]]);
  notices.tell('failed');
  assert.deepEqual([said, heard], [['The latest changes could not be saved. | OK'], [true, false]]);
});

test('one comes in place of the other', () => {
  const { said, heard, own, notices } = start();
  notices.leaveTo(own);
  notices.tell('failed');
  notices.tell('full');
  assert.deepEqual([said.at(-1), heard], ['', [true]]);
  notices.tell('failed');
  assert.deepEqual([said.at(-1), heard], ['The latest changes could not be saved. | OK', [true, false]]);
});

test('what was so before the app started it hears then, and the page no longer says it', () => {
  const { said, heard, own, notices } = start();
  notices.tell('full');
  assert.equal(said.length, 1);
  notices.leaveTo(own);
  assert.deepEqual([said.at(-1), heard], ['', [true]]);
});

test('an app that starts later leaves the page its own notice as it is', () => {
  const { said, own, notices } = start();
  notices.tell('elsewhere');
  notices.leaveTo(own);
  assert.equal(said.length, 1);
});
