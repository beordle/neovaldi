// How many pixels valdi_glass/web/page_viewport.mjs has drawn for a screen.
//   node --test valdi_glass/tools/page_viewport_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { renderedDensity } from '../web/page_viewport.mjs';

test('each pixel of the screen gets whole pixels of the canvas', () => {
  for (const density of [0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.2, 2.625, 3]) {
    assert.ok(Number.isInteger(renderedDensity(density) / density), `${density}`);
  }
});

test('no screen is drawn for more than three pixels a point', () => {
  for (const density of [1.5, 1.75, 3, 3.5, 4]) assert.ok(renderedDensity(density) <= 3, `${density}`);
});
