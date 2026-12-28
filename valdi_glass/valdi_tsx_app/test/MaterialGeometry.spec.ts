import 'jasmine/src/jasmine';
import { lampAt, tileAt } from '../src/materials/MaterialGeometry';
import { CARD, LOOKS } from '../src/materials/Materials';

const STAGE = { width: 393, height: 852, top: 150, bottomInset: 34, keyboardInset: 0 };

describe('the lamp over the materials', () => {
  it('is in its place for a finger in the middle, and never further off than one', () => {
    expect(lampAt({ x: 196.5, y: 426 }, STAGE)).toEqual({ x: 0, y: 0 });
    expect(lampAt({ x: 9000, y: -9000 }, STAGE)).toEqual({ x: 1, y: -1 });
  });
});

describe('the table of materials', () => {
  it('has every one in sight and clear of the others, on a tall screen and on a low one', () => {
    for (const stage of [STAGE, { ...STAGE, width: 320, height: 568, top: 140 }]) {
      const tiles = LOOKS.map((_, i) => tileAt(i, LOOKS.length, CARD, stage, 34));
      tiles.forEach(({ left, top, width, height }, i) => {
        expect(left).toBeGreaterThanOrEqual(i % 2 === 0 ? 0 : tiles[i - 1].left + width);
        expect(left + width).toBeLessThanOrEqual(stage.width);
        expect(top).toBeGreaterThanOrEqual(i < 2 ? stage.top : tiles[i - 2].top + height);
        expect(top + height).toBeLessThanOrEqual(stage.height - 34);
      });
    }
  });
});
