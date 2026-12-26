import 'jasmine/src/jasmine';
import { cellAt, onTable, peeledBy, POUCH, ShakeCounter, spilled, STICKER, topmostAt } from '../src/stickers/StickerGeometry';
import { insideOfPack, SERIES, SPILLED, VOLUMES } from '../src/stickers/Stickers';

const STAGE = { width: 393, height: 852, bottomInset: 0, keyboardInset: 0, top: 150 };

describe('StickerGeometry', () => {
  it('has as many stickers in every pack, no two alike, with the one on its front', () => {
    for (const series of SERIES) {
      for (let volume = 0; volume < VOLUMES; volume++) {
        const inside = insideOfPack(series, volume);
        expect(inside.length).toBe(SPILLED);
        expect(new Set(inside).size).toBe(SPILLED);
        expect(inside).toContain(series.heroes[volume]);
      }
    }
  });

  it('lays the packs on the table, none over another', () => {
    const places = SERIES.map((_, i) => onTable(i, STAGE));
    places.forEach((a, i) => {
      expect(a.x - (POUCH.width * a.scale) / 2).toBeGreaterThan(0);
      expect(a.y + (POUCH.height * a.scale) / 2).toBeLessThan(STAGE.height);
      places.slice(i + 1).forEach(b => {
        const apart = Math.abs(a.x - b.x) >= POUCH.width * a.scale || Math.abs(a.y - b.y) >= POUCH.height * a.scale;
        expect(apart).toBe(true);
      });
    });
  });

  it('spills every sticker to a place of its own inside the table', () => {
    const table = { left: 8, top: 160, width: 377, height: 400 };
    const places = Array.from({ length: SPILLED }, (_, i) => spilled(i, SPILLED, table));
    places.forEach((a, i) => {
      expect(a.x).toBeGreaterThan(table.left);
      expect(a.y).toBeLessThan(table.top + table.height);
      places.slice(i + 1).forEach(b => expect(Math.hypot(a.x - b.x, a.y - b.y)).toBeGreaterThan(STICKER * a.scale * 0.6));
    });
  });

  it('finds the sticker on top under a finger', () => {
    const place = { ...cellAt(4, 3, 3, { left: 0, top: 0, width: 300, height: 300 }), scale: 1, rotation: 0 };
    expect(topmostAt({ x: 150, y: 150 }, [place, undefined, place])).toBe(2);
    expect(topmostAt({ x: 10, y: 10 }, [place])).toBeUndefined();
  });

  it('counts a shake each time the hand turns back', () => {
    const shakes = new ShakeCounter(20);
    shakes.begin();
    const counted = [5, 30, 60, 50, 35, 10, -20, 5, 6].map(at => shakes.moveTo(at));
    expect(counted).toEqual([false, true, false, false, true, false, false, true, false]);
  });

  it('peels from the side the finger goes away from', () => {
    const { fold, foldAngle } = peeledBy(30, 0, 60);
    expect(fold).toBeCloseTo(0.5);
    expect(Math.cos(foldAngle)).toBeCloseTo(-1);
  });

});
