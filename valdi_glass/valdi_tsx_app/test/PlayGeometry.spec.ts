import 'jasmine/src/jasmine';
import { gapBetween, NECK_REACH } from 'valdi_tsx_app/src/liquid/LiquidGeometry';
import { BALL, ballAtRest, dropAt, edgeSwell, islandLayout, petalAt, petals, tether } from 'valdi_tsx_app/src/play/PlayGeometry';

const WIDTH = 393;

describe('the geometry of the plays', () => {
  it('rests a ball half in the edge, joined to it', () => {
    (['left', 'right'] as const).forEach(side => {
      const ball = { x: ballAtRest(side, WIDTH), y: 400 };
      expect(gapBetween(dropAt(ball, BALL), edgeSwell(ball, WIDTH))).toBe(0);
    });
  });

  it('carries a neck without a hole until it breaks, and hides its beads then', () => {
    const drop = dropAt({ x: WIDTH - 100, y: 400 }, BALL);
    const beads = tether({ x: WIDTH, y: 400 }, drop, false);
    [...beads.slice(1), drop].forEach((next, i) => expect(gapBetween(beads[i], next)).toBeLessThan(NECK_REACH));
    tether({ x: WIDTH, y: 400 }, drop, true).forEach(bead => expect(gapBetween(bead, drop)).toBe(0));
  });

  it('chooses the petal the finger points at, and none near the middle', () => {
    petals({ x: 0, y: 0 }, 5, 80).forEach((point, i) => expect(petalAt(point.x, point.y, 5)).toBe(i));
    expect(petalAt(10, 10, 5)).toBeUndefined();
  });

  it('keeps the island and its drops on the screen and joined', () => {
    [true, false].forEach(open => {
      const { island, drops } = islandLayout(WIDTH, 140, 2, open);
      expect(gapBetween(island, drops[0])).toBeLessThan(NECK_REACH);
      expect(gapBetween(drops[0], drops[1])).toBeLessThan(NECK_REACH);
      [island, ...drops].forEach(({ left, width }) => {
        expect(left).toBeGreaterThanOrEqual(0);
        expect(left + width).toBeLessThanOrEqual(WIDTH);
      });
    });
  });
});
