import 'jasmine/src/jasmine';
import { backOf, chainOf, clinging, drawnTo, fieldAt, pullAt, snapped } from '../src/wall/WallGeometry';

describe('WallGeometry', () => {
  it('shows the edge of the side that is near', () => {
    expect(backOf({ tiltX: 0, tiltY: 30 }, 10).x).toBeCloseTo(-5);
    expect(backOf({ tiltX: 30, tiltY: 0 }, 10).y).toBeCloseTo(5);
    expect(Math.abs(backOf({ tiltX: 0, tiltY: 0 }, 10).x)).toBe(0);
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
