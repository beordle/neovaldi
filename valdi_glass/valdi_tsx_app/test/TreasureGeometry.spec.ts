import 'jasmine/src/jasmine';
import { atRest, FACING, onShelf, turnedOn, turnedOver } from '../src/treasures/TreasureGeometry';
import { COLLECTION, SIZES } from '../src/treasures/Treasures';

const STAGE = { width: 393, height: 852, top: 170, bottomInset: 34, keyboardInset: 0 };

describe('a treasure in the hand', () => {
  it('goes with the finger, round as often as it likes but never over its head', () => {
    expect(turnedOn(FACING, 100, 0).y).toBeGreaterThan(0);
    expect(turnedOn(FACING, 5000, 0).y).toBeGreaterThan(720);
    expect(Math.abs(turnedOn(FACING, 0, 5000).x)).toBeLessThan(90);
  });

  it('comes to rest upright, on the side that is nearer', () => {
    expect(atRest({ x: 30, y: 80 })).toEqual({ x: 0, y: 0 });
    expect(atRest({ x: 30, y: 100 })).toEqual({ x: 0, y: 180 });
    expect(atRest({ x: 0, y: 700 })).toEqual({ x: 0, y: 720 });
  });

  it('is turned over from one side to the other', () => {
    expect(turnedOver(FACING).y).toBe(180);
    expect(turnedOver({ x: 10, y: 185 }).y).toBe(360);
  });
});

describe('the cabinet', () => {
  it('has every treasure on its shelf, inside the stage and clear of the others', () => {
    const places = COLLECTION.map(({ treasure }, i) => ({ ...onShelf(i, COLLECTION.length, SIZES[treasure.kind], STAGE, 34), size: SIZES[treasure.kind] }));
    places.forEach(({ x, y, scale, shelf, size }, i) => {
      expect(x - (size.width * scale) / 2).toBeGreaterThanOrEqual(0);
      expect(x + (size.width * scale) / 2).toBeLessThanOrEqual(STAGE.width);
      // What is drawn takes four fifths of its size.
      expect(y - size.height * scale * 0.4).toBeGreaterThanOrEqual(i < 2 ? STAGE.top : places[i - 2].shelf);
      expect(shelf).toBeLessThan(STAGE.height - 34);
    });
  });
});
