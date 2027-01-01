// How many pixels valdi_glass/web/page_viewport.mjs has drawn for a screen.
//   node --test valdi_glass/tools/page_viewport_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import { covered, renderedDensity } from '../web/page_viewport.mjs';

const DENSITIES = [0.25, 0.333, 0.5, 0.67, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.2, 2.625, 3];
const near = (a, b) => Math.abs(a - b) < 1e-3;

test('each pixel of the screen gets whole pixels of the canvas', () => {
  for (const density of DENSITIES) {
    const { dpr, perScreenPixel } = renderedDensity(density, 1280, 800);
    assert.ok(Number.isInteger(perScreenPixel) && near(dpr, density * perScreenPixel), `${density}`);
  }
});

test('a coarse screen gets more than one of them', () => {
  for (const density of [1, 1.25, 1.5]) assert.equal(renderedDensity(density, 1280, 800).perScreenPixel, 2, `${density}`);
  for (const density of [2, 3]) assert.equal(renderedDensity(density, 1280, 800).perScreenPixel, 1, `${density}`);
});

test('a point has from one to three pixels', () => {
  for (const density of [...DENSITIES, 3.5, 4]) {
    const { dpr } = renderedDensity(density, 1280, 800);
    assert.ok(dpr >= 0.999 && dpr <= 3, `${density}`);
  }
});

test('a large page is drawn no larger than a device can, and stays on whole pixels', () => {
  // Screens of 4K, 5K and 5120 x 1440, at the scales that systems and browsers offer.
  for (const [width, height] of [[3840, 2160], [5120, 2880], [5120, 1440]]) {
    for (const density of [0.5, 0.67, 0.75, 1, 1.25, 1.5, 2]) {
      const w = Math.round(width / density), h = Math.round(height / density);
      // More points than pixels: none can be drawn smaller than a pixel.
      if (w > 7000) continue;
      const { dpr, perScreenPixel } = renderedDensity(density, w, h);
      assert.ok(Math.max(w, h) * dpr <= 8192, `${width} at ${density}`);
      if (density >= 1) assert.ok(near(dpr, density * perScreenPixel), `${width} at ${density}`);
    }
  }
});

test('an app hears of the keyboard each time that it changes', async () => {
  const stop = new AbortController(), told = [];
  const changes = covered.changes({}, { signal: stop.signal, tell: (values) => told.push(values) });
  for (const height of [0, 300, 300, 260, 0]) covered._tell(height);
  stop.abort();
  await changes;
  covered._tell(200);
  assert.deepEqual(told, [{ height: 300 }, { height: 260 }, { height: 0 }]);
});
