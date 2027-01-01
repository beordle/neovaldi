// What an app gets of the page's fonts.
//   node --test valdi_glass/tools/page_fonts_test.mjs

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { Fonts } from '../web/page_fonts.mjs';

globalThis.XMLHttpRequest = class {
  open(method, url, isLater) { Object.assign(this, { url: new URL(url), isLater }); }
  overrideMimeType(type) { this.type = type; }
  send() {
    // As a browser reads such text: the upper half of the bytes lies elsewhere.
    this.status = 200;
    this.responseText = Array.from(readFileSync(this.url), (byte) => String.fromCharCode(byte < 0x80 ? byte : 0xF700 + byte)).join('');
    assert.deepEqual([this.isLater, this.type], [false, 'text/plain; charset=x-user-defined']);
  }
};
test('a font is given as it lies on the page', () => {
  for (const name of ['Inter', 'RobotoMono']) {
    const file = readFileSync(new URL(`../web/fonts/${name}.ttf`, import.meta.url));
    assert.ok(Buffer.from(new Fonts().file({ name }).content).equals(file), name);
  }
});
test('no other file is', () => { assert.throws(() => new Fonts().file({ name: 'toString' }), { name: 'NotFoundError' }); });
