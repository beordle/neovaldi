import 'jasmine/src/jasmine';
import { angleTo, around, crossed, cutApart, nearestCut } from '../src/light/LightGeometry';

describe('LightGeometry', () => {
  const whole = { left: 16, top: 100, width: 360, height: 120 };

  it('measures angles as a beam takes them', () => {
    expect(angleTo({ x: 0, y: 0 }, { x: 5, y: 0 })).toBeCloseTo(0);
    expect(angleTo({ x: 0, y: 0 }, { x: 0, y: 5 })).toBeCloseTo(90);
  });

  it('cuts into pieces that fill the whole but for the gaps', () => {
    expect(cutApart(whole, 3, [false, false], 24).length).toBe(1);
    const pieces = cutApart(whole, 3, [true, false], 24);
    expect(pieces.map(piece => piece.length)).toEqual([1, 2]);
    expect(around(pieces[1]).left - around(pieces[0]).left - around(pieces[0]).width).toBeCloseTo(24);
    expect(around(pieces[1]).left + around(pieces[1]).width).toBeCloseTo(376);
  });

  it('cuts where the finger is nearest, once', () => {
    expect(nearestCut(whole, 3, [false, false], 100)).toBe(0);
    expect(nearestCut(whole, 3, [true, false], 100)).toBe(1);
    expect(nearestCut(whole, 3, [true, true], 100)).toBeUndefined();
  });

  it('takes a finger that went all the way over, either way', () => {
    expect(crossed(whole, 80, 230)).toBe(true);
    expect(crossed(whole, 230, 80)).toBe(true);
    expect(crossed(whole, 80, 150)).toBe(false);
  });
});
