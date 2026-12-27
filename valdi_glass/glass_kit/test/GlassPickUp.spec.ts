import { GLASS_PICK_UP_VEIL, GlassPickUpOrder, heldIn, raisedTo, settled, turnedBy } from 'glass_kit/src/GlassPickUpOrder';
import 'jasmine/src/jasmine';

const AT_REST: GlassPickUpOrder = { raised: [] };

describe('what is picked up', () => {
  it('is over the veil before it sets off, and until it has come to rest', () => {
    const risen = raisedTo(AT_REST, 'a');
    expect(heldIn(risen, 'a').up).toBe(false);
    expect(heldIn(risen, 'a').zIndex).toBeGreaterThan(GLASS_PICK_UP_VEIL);
    const up = { ...risen, up: 'a' };
    expect(heldIn(settled(up), 'a')).toEqual(heldIn(up, 'a'));
    const goingBack = { ...up, up: undefined };
    expect(heldIn(goingBack, 'a').raised).toBe(true);
    expect(heldIn(settled(goingBack), 'a')).toEqual(heldIn(AT_REST, 'a'));
  });

  it('is above one that is still on its way back, which stays over the veil', () => {
    const order = { ...raisedTo({ up: 'a', raised: ['a'] }, 'b'), up: 'b' };
    expect(heldIn(order, 'b').zIndex).toBeGreaterThan(heldIn(order, 'a').zIndex ?? Infinity);
    expect(heldIn(order, 'a').zIndex).toBeGreaterThan(GLASS_PICK_UP_VEIL);
    expect(settled(order).raised).toEqual(['b']);
  });

  it('comes up again on the way back without being there twice', () => {
    expect(raisedTo({ raised: ['a', 'b'] }, 'a').raised).toEqual(['b', 'a']);
  });

  it('alone is turned by the finger', () => {
    const turn = turnedBy(50, 0, 30);
    const order = { up: 0, raised: [0] };
    expect(heldIn(order, 0, turn).turn).toEqual(turn);
    expect(heldIn(order, 1, turn)).toEqual({ up: false, raised: false, zIndex: undefined, turn: undefined });
  });

  it('turns with the finger, and no further than it may', () => {
    expect(turnedBy(50, 0, 30).tiltY).toBeCloseTo(11, 5);
    expect(turnedBy(0, 1000, 30).tiltX).toBe(-30);
    expect(Math.abs(turnedBy(80, 80, 0).tiltX)).toBe(0);
  });
});
