import 'jasmine/src/jasmine';
import { cameOff, CARD_TALL, goesOn, onPack, openedBy, PACK_ROOM, PACK_TALL, packStage, thrown } from '../src/packs/PackGeometry';
import { CARDS_IN_PACK, PACKS } from '../src/packs/Packs';

describe('Card packs', () => {
  const stage = packStage({ left: 0, top: 100, width: 390, height: 560 });

  it('hold five cards each and open five ways', () => {
    expect(PACKS.every(({ cards }) => cards.length === CARDS_IN_PACK)).toBeTrue();
    expect(new Set(PACKS.map(({ opening }) => opening)).size).toBe(5);
    expect(new Set(PACKS.map(({ finish }) => finish)).size).toBe(5);
  });

  it('fit the stage, the cards inside the pack', () => {
    expect(stage.middle).toEqual({ x: 195, y: 380 });
    expect(stage.packWidth * PACK_TALL).toBeLessThan(560);
    expect(stage.cardWidth * CARD_TALL).toBeLessThan(560);
    expect(0.84 * CARD_TALL).toBeLessThan(PACK_TALL * 0.83);
  });

  it('are opened from a point on the pack, wherever the finger is', () => {
    expect(onPack(stage, stage.middle)).toEqual({ x: 0.5, y: 0.5 });
    const far = onPack(stage, { x: 0, y: 5000 });
    expect(far.x).toBeCloseTo(0.5 - 0.5 / PACK_ROOM);
    expect(far.y).toBeCloseTo(0.5 + 0.5 / PACK_ROOM);
  });

  it('follow a finger that tears or peels, and no other', () => {
    expect(openedBy('tear', -40, 0, 200)).toBe(0);
    expect(cameOff('tear', openedBy('tear', 200, 0, 200))).toBeTrue();
    expect(goesOn('tear', openedBy('tear', 40, 0, 200))).toBeFalse();
    expect(goesOn('peel', openedBy('peel', -110, 110, 200))).toBeTrue();
    expect(openedBy('peel', 110, -110, 200)).toBe(0);
    expect(openedBy('burst', 200, 200, 200)).toBe(0);
  });

  it('let a card fly the way it was thrown', () => {
    expect(thrown(-3, 0, 800)).toEqual({ x: -800, y: 0, turn: -0.7 });
    expect(thrown(0, 0, 800).x).toBeGreaterThan(0);
  });
});
