import 'jasmine/src/jasmine';
import { inHand, laidOut, middleOf, pointedAt, tornStrip } from '../src/cards/CardGeometry';
import { CARD, CARDS, PACK_SIZE, packOf } from '../src/cards/Cards';

const STAGE = { width: 393, height: 852, bottomInset: 0, keyboardInset: 0, top: 150 };

describe('CardGeometry', () => {
  it('has five different cards in a pack, and every card in a few packs', () => {
    const seen = new Set<string>();
    for (let opened = 0; opened < 8; opened++) {
      const names = packOf(opened).map(({ name }) => name);
      expect(new Set(names).size).toBe(PACK_SIZE);
      names.forEach(name => seen.add(name));
    }
    expect(seen.size).toBe(CARDS.length);
  });

  it('points to the card of a hand that is under the finger', () => {
    const middle = middleOf(STAGE);
    for (let i = 0; i < CARDS.length; i++) {
      const { x, y } = inHand(i, CARDS.length, i, middle);
      expect(pointedAt({ x, y }, CARDS.length, middle)).toBe(i);
    }
    expect(pointedAt({ x: -500, y: middle.y }, CARDS.length, middle)).toBe(0);
  });

  it('lays cards out on the stage, none over another', () => {
    const places = CARDS.map((_, i) => laidOut(i, [3, 2, 3], STAGE, 16));
    places.forEach((a, i) => {
      expect(a.x - (CARD.width * a.scale) / 2).toBeGreaterThan(0);
      expect(a.x + (CARD.width * a.scale) / 2).toBeLessThan(STAGE.width);
      expect(a.y - (CARD.height * a.scale) / 2).toBeGreaterThan(STAGE.top);
      expect(a.y + (CARD.height * a.scale) / 2).toBeLessThan(STAGE.height);
      places.slice(i + 1).forEach(b => {
        const apart = Math.max(Math.abs(a.x - b.x) - CARD.width * a.scale, Math.abs(a.y - b.y) - CARD.height * a.scale);
        expect(apart).toBeGreaterThan(0);
      });
    });
  });

  it('keeps the strip that comes off a pack at the place it is torn at', () => {
    expect(tornStrip(0, 258)).toEqual({ rotation: 0, dx: 0, dy: -0 });
    const width = 120;
    const { rotation, dx, dy } = tornStrip(width, 258);
    // Its right end, half its width from its middle, is where it was.
    expect((width / 2) * Math.cos(rotation) + dx).toBeCloseTo(width / 2);
    expect((width / 2) * Math.sin(rotation) + dy).toBeCloseTo(0);
  });
});
