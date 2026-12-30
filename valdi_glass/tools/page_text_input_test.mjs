// What valdi_glass/web/page_text_input.mjs asks of the browser for the field that is edited.
//   node --test valdi_glass/tools/page_text_input_test.mjs
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import test from 'node:test';

// The engine is not needed, nor built where this runs.
registerHooks({
  resolve: (name, context, next) => (name.endsWith('/page_engine.mjs')
    ? { url: 'data:text/javascript,export const allocCString = () => 0;', shortCircuit: true } : next(name, context)),
});
const { createTextInput } = await import('../web/page_text_input.mjs');

const PLAIN = 0, PASSWORD = 1, MULTILINE = 2;

function control() {
  return {
    value: '', style: {}, selectionStart: 0, selectionEnd: 0, selectionDirection: 'none',
    classList: { add() {}, remove() {} },
    addEventListener() {}, focus() {}, blur() {},
    setSelectionRange(start, end) { [this.selectionStart, this.selectionEnd] = [start, end]; },
  };
}
function page() {
  globalThis.document = { addEventListener() {} };
  const mod = { _malloc: () => 0, _neovaldi_text_input_frame: () => 0 };
  const inputEl = control(), textareaEl = control();
  createTextInput({ mod, inputEl, textareaEl, keyboard: { setEditing() {} } });
  return { field: mod.textInput, inputEl, textareaEl };
}

test('what a field is for stays when it asks for another keyboard', () => {
  const { field, inputEl } = page();
  field.begin('secret', 6, 6, PASSWORD, 0, 0);
  assert.equal(inputEl.autocomplete, 'off');
  field.describe('current-password');
  // The password is shown.
  field.setField(PLAIN, 0, 1);
  assert.equal(inputEl.type, 'text');
  assert.equal(inputEl.enterKeyHint, 'done');
  assert.equal(inputEl.autocomplete, 'current-password');
});

test('the next field is for nothing until that is said', () => {
  const { field, inputEl, textareaEl } = page();
  field.begin('', 0, 0, PLAIN, 0, 0);
  field.describe('email');
  field.begin('', 0, 0, PLAIN, 0, 0);
  assert.equal(inputEl.autocomplete, 'off');
  field.begin('', 0, 0, MULTILINE, 0, 0);
  assert.equal(textareaEl.autocomplete, 'off');
});
