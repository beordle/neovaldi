import 'jasmine/src/jasmine';
import {
  bumpOn,
  dockHeightOf,
  gapBetween,
  hangingOver,
  insideOf,
  motherRect,
  NECK_REACH,
  neckBeads,
  Rect,
  rectAt,
} from 'valdi_tsx_app/src/liquid/LiquidGeometry';

const STAGE = { width: 393, height: 852, bottomInset: 34, keyboardInset: 0, top: 110 };
const contains = (outer: Rect, inner: Rect): boolean =>
  inner.left >= outer.left &&
  inner.top >= outer.top &&
  inner.left + inner.width <= outer.left + outer.width &&
  inner.top + inner.height <= outer.top + outer.height;

describe('the geometry of the drops', () => {
  const mother = motherRect(STAGE);

  it('keeps the composer over what covers the bottom', () => {
    expect(mother.top + mother.height).toBe(852 - 34);
    const typed = motherRect({ ...STAGE, keyboardInset: 300 });
    expect(typed.top + typed.height).toBeLessThan(852 - 300);
  });

  it('has the blur of what scrolls under the composer end a margin over it, with and without the keyboard', () => {
    expect(dockHeightOf(STAGE, mother.top)).toBe(34 + 52 + 16);
    const typing = { ...STAGE, keyboardInset: 300 };
    expect(dockHeightOf(typing, motherRect(typing).top)).toBe(8 + 52 + 16);
  });

  it('hides a drop wholly inside its host, wherever it is asked to be', () => {
    [-100, 0, 40, 200, 390, 900].forEach(x => expect(contains(mother, insideOf(mother, x))).toBe(true));
    const disc = rectAt(100, 100, 52, 52);
    expect(contains(disc, insideOf(disc, 0, 44))).toBe(true);
  });

  it('raises a bump that stays on its host', () => {
    [0, 200, 393].forEach(x => {
      const bump = bumpOn(mother, x, 80);
      expect(bump.top).toBeLessThan(mother.top);
      expect(bump.top + bump.height).toBeGreaterThan(mother.top);
      expect(bump.left).toBeGreaterThan(mother.left);
      expect(bump.left + bump.width).toBeLessThan(mother.left + mother.width);
    });
  });

  it('hangs a drop within the reach of a neck, and no closer', () => {
    const gap = gapBetween(hangingOver(mother, 200, 90, 42), mother);
    expect(gap).toBeGreaterThan(0);
    expect(gap).toBeLessThan(NECK_REACH);
  });

  it('measures the gap across a corner', () => {
    expect(gapBetween(rectAt(0, 0, 10, 10), rectAt(13, 14, 10, 10))).toBeCloseTo(5, 5);
    expect(gapBetween(rectAt(0, 0, 10, 10), rectAt(4, 4, 10, 10))).toBe(0);
  });

  it('carries a long neck in beads near enough to each other to fuse', () => {
    const from = { x: 300, y: 790 };
    // As far as the drop of the tether goes before it breaks.
    const to = { x: 300, y: 790 - 120 * 0.72 };
    const beads = neckBeads(from, to, 5);
    for (let i = 1; i < beads.length; i++) {
      expect(gapBetween(beads[i - 1], beads[i])).toBeLessThan(NECK_REACH);
    }
    expect(neckBeads(from, { x: 300, y: 780 }, 5)[0].width).toBeGreaterThan(beads[0].width);
  });
});
