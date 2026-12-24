import { wheelRest, wheelRowLook } from '../src/GlassWheel';

describe('GlassWheel', () => {
  it('comes to rest on the nearest row, a flick included, and never past an end', () => {
    expect(wheelRest(1.4, 0, 4)).toBe(1);
    expect(wheelRest(1.4, 0.3, 4)).toBe(2);
    expect(wheelRest(-0.5, -3, 4)).toBe(0);
    expect(wheelRest(3.4, 5, 4)).toBe(3);
    expect(wheelRest(0, 0, 0)).toBe(0);
  });

  it('shows the chosen row whole, its neighbours fainter, and nothing further off', () => {
    expect(wheelRowLook(0)).toEqual({ opacity: 1, scale: 1 });
    expect(wheelRowLook(1).opacity).toBeCloseTo(0.6, 5);
    expect(wheelRowLook(-1)).toEqual(wheelRowLook(1));
    expect(wheelRowLook(1.6).opacity).toBeCloseTo(0, 5);
    expect(wheelRowLook(3).opacity).toBe(0);
  });
});
