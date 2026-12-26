import 'jasmine/src/jasmine';
import { chainOf, clinging, drawnTo, fieldAt, FOCUS_GROWTH, inFocus, pullAt, snapped } from '../src/wall/WallGeometry';

describe('WallGeometry', () => {
  it('has what is in focus grow, and the rest make room for it all the way from one to the next', () => {
    const size = { width: 126, height: 182 };
    expect(inFocus(0, 0, size, 12)).toEqual(jasmine.objectContaining({ x: 0, y: 0, scale: 1 + FOCUS_GROWTH, lift: 1 }));
    expect(inFocus(1, 0, size, 12).scale).toBeCloseTo(1);
    for (let offX = 0; offX <= 1; offX += 0.125) {
      for (let offY = 0; offY <= 1; offY += 0.125) {
        const wall = Array.from({ length: 25 }, (_, i) => inFocus((i % 5) - 2 - offX, Math.floor(i / 5) - 2 - offY, size, 12));
        wall.forEach((a, i) =>
          wall.slice(i + 1).forEach(b => {
            const reach = (a.scale + b.scale) / 2;
            const apart = Math.max(Math.abs(a.x - b.x) - size.width * reach, Math.abs(a.y - b.y) - size.height * reach);
            expect(apart).toBeGreaterThan(0);
          }),
        );
      }
    }
  });

  it('draws what is near more than what is far, and turns the side under the finger away', () => {
    expect(pullAt(0, 100)).toBe(1);
    expect(pullAt(50, 100)).toBeGreaterThan(pullAt(150, 100));
    const cover = drawnTo({ x: 40, y: 0 }, { x: 0, y: 0 }, 100);
    expect(cover.tiltY).toBeGreaterThan(5);
    expect(cover.tiltY).not.toBeGreaterThan(24);
    expect(cover.dx).toBeGreaterThan(0);
    expect(drawnTo({ x: 9, y: 9 }, { x: 9, y: 9 }, 100).tiltX).toBeCloseTo(0);
  });

  it('clings to whole numbers', () => {
    expect(clinging(3)).toBeCloseTo(3);
    expect(clinging(3.5)).toBeCloseTo(3.5);
    expect(clinging(3.1) - 3).toBeLessThan(0.05);
  });

  it('has the field go from north to south', () => {
    const poles = [{ x: 0, y: 0, north: true }, { x: 100, y: 0, north: false }];
    const between = fieldAt({ x: 50, y: 0 }, poles);
    expect(between.x).toBeGreaterThan(0);
    expect(between.y).toBeCloseTo(0);
  });

  it('snaps to an end that attracts and is thrown off by one that repels', () => {
    const other = { x: 100, y: 100, turned: false };
    expect(snapped({ x: 110, y: 165, turned: false }, [other], 60)).toEqual({ x: 100, y: 160 });
    expect(snapped({ x: 110, y: 165, turned: true }, [other], 60)?.y).toBeGreaterThan(165);
    expect(snapped({ x: 300, y: 165, turned: false }, [other], 60)).toBeUndefined();
  });

  it('knows which blocks hold together', () => {
    const at = (y: number) => ({ x: 0, y, turned: false });
    expect(chainOf([at(0), at(120), at(60), at(300)], 0, 60)).toEqual([0, 2, 1]);
  });
});
