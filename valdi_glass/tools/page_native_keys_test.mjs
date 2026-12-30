// What valdi_glass/web/page_native_keys.mjs tells an app of a key.
//   node --test valdi_glass/tools/page_native_keys_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { KeyReader } from '../web/page_native_keys.mjs';

const SHIFT = 2, CONTROL = 4, OPTION = 8, COMMAND = 16;
const press = (key, code, held = {}) => {
  const { states = [], ...others } = held;
  return { type: 'keydown', key, code, repeat: false, location: 0, shiftKey: false, ctrlKey: false, altKey: false, metaKey: false, getModifierState: (name) => states.includes(name), ...others };
};
const read = (reader, ...event) => { const { key, typed, modifiers } = reader.read(press(...event)); return [key, typed, modifiers]; };

test('Option changes what a key types and not which it is', () => {
  const mac = new KeyReader(true);
  assert.deepEqual(read(mac, 'ß', 'KeyS', { altKey: true, metaKey: true }), ['s', 'ß', OPTION | COMMAND]);
  assert.deepEqual(read(mac, 'Dead', 'KeyE', { altKey: true }), ['e', '', OPTION]);
  assert.deepEqual(read(mac, '\u00a0', 'Space', { altKey: true }), ['Space', '\u00a0', OPTION]);
  assert.deepEqual(read(mac, 'ArrowLeft', 'ArrowLeft', { altKey: true }), ['ArrowLeft', '', OPTION]);
});

test('a key is where the keyboard has it', () => {
  const mac = new KeyReader(true);
  // A French one: A is where English has Q.
  mac.read(press('a', 'KeyQ'));
  assert.deepEqual(read(mac, '‡', 'KeyQ', { altKey: true }), ['a', '‡', OPTION]);
});

test('Control is told as it is', () => {
  assert.deepEqual(read(new KeyReader(false), 's', 'KeyS', { ctrlKey: true }), ['s', 's', CONTROL]);
  assert.deepEqual(read(new KeyReader(true), 'S', 'KeyS', { ctrlKey: true, shiftKey: true }), ['S', 'S', CONTROL | SHIFT]);
});

test('AltGr writes, and holds nothing', () => {
  assert.deepEqual(read(new KeyReader(false), '€', 'KeyE', { ctrlKey: true, altKey: true, states: ['AltGraph'] }), ['€', '€', 0]);
  assert.deepEqual(read(new KeyReader(false), 's', 'KeyS', { altKey: true }), ['s', 's', OPTION]);
});

test('the space bar has a name, and a key its phases', () => {
  const reader = new KeyReader(false);
  assert.deepEqual(read(reader, ' ', 'Space'), ['Space', ' ', 0]);
  assert.deepEqual([{}, { repeat: true }, { type: 'keyup' }].map((held) => reader.read(press('a', 'KeyA', held)).phase), [1, 2, 4]);
});
