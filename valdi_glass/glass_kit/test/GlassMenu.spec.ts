import { GlassAnchor, GlassAnchorBounds } from 'glass_kit/src/GlassAnchor';
import { GlassKeys } from 'glass_kit/src/GlassKeys';
import { facePose, growFrom, rowsPose } from 'glass_kit/src/GlassMenuMorph';
import { GlassMenuItem, GlassMenuStore } from 'glass_kit/src/GlassMenuStore';
import 'jasmine/src/jasmine';
import { runWithoutHostBridge } from './runWithoutHostBridge';

runWithoutHostBridge();

const BOUNDS: GlassAnchorBounds = { width: 400, height: 800, top: 50, bottom: 100, side: 16 };
const button = (x: number, y: number): GlassAnchor => ({ x, y, width: 44, height: 44 });

describe('growFrom', () => {
  it('keeps a corner of the menu on the button', () => {
    expect(growFrom(button(40, 100), 200, 300, BOUNDS)).toEqual({ left: 40, top: 100, width: 200, height: 300 });
    // From the bottom trailing corner it grows up and back.
    expect(growFrom(button(330, 600), 200, 300, BOUNDS)).toEqual({ left: 174, top: 344, width: 200, height: 300 });
  });

  it('stays on the screen where neither way has room', () => {
    const frame = growFrom(button(180, 380), 300, 600, BOUNDS);
    expect(frame.left).toBeGreaterThanOrEqual(16);
    expect(frame.left + frame.width).toBeLessThanOrEqual(384);
    expect(frame.top).toBeGreaterThanOrEqual(50);
    expect(frame.top + frame.height).toBeLessThanOrEqual(700);
  });
});

describe('rowsPose', () => {
  const anchor = button(40, 100);
  const frame = growFrom(anchor, 220, 180, BOUNDS);
  it('makes the menu as wide as the button, its corner in place', () => {
    const { scale, translationX, translationY } = rowsPose(false, anchor, frame);
    expect(frame.width * scale).toBeCloseTo(44);
    // An element scales about its middle.
    expect((frame.width * (1 - scale)) / 2 + translationX).toBeCloseTo(0);
    expect((frame.height * (1 - scale)) / 2 + translationY).toBeCloseTo(0);
  });

  it('is sharp and in full when open, and the icon is not', () => {
    expect(rowsPose(true, anchor, frame)).toEqual({ scale: 1, translationX: 0, translationY: 0, opacity: 1, blur: 0 });
    expect(facePose(false, anchor, frame)).toEqual({ scale: 1, translationX: 0, translationY: 0, opacity: 1, blur: 0 });
    expect(facePose(true, anchor, frame).opacity).toBe(0);
  });
});

describe('GlassMenuStore', () => {
  const face = { icon: 'plus' as const, iconSize: 20 };
  const source = {};
  let keys: GlassKeys;
  let store: GlassMenuStore;
  let done: string[];
  let items: GlassMenuItem[];

  beforeEach(() => {
    keys = new GlassKeys();
    store = new GlassMenuStore(keys);
    done = [];
    items = [
      { title: 'a', onTap: () => done.push('a') },
      { title: 'b', enabled: false, onTap: () => done.push('b') },
      { title: 'c', onTap: () => done.push('c') },
    ];
  });

  it('is the button first, and grows from it', () => {
    const seen: boolean[] = [];
    store.subscribe(() => seen.push(store.current!.open));
    store.present(source, button(0, 0), face, items);
    expect(seen).toEqual([false, true]);
    expect(store.isOutFor(source)).toBe(true);
  });

  it('keeps the glass until it is the button again', () => {
    store.present(source, button(0, 0), face, items);
    store.dismiss();
    expect(store.current!.open).toBe(false);
    expect(store.isOutFor(source)).toBe(true);
    const { serial } = store.current!;
    // Turned round on its way back, it is the same glass.
    store.present(source, button(0, 0), face, items);
    expect(store.current!.serial).toBe(serial);
    store.abandon(source);
    expect(store.current).toBeUndefined();
  });

  it('closes and does what was chosen, and nothing for an item out of use', () => {
    store.present(source, button(0, 0), face, items);
    store.choose(1);
    expect(store.current!.open).toBe(true);
    store.choose(2);
    expect(store.current!.open).toBe(false);
    store.choose(0);
    expect(done).toEqual(['c']);
  });

  it('is not opened without items', () => {
    store.present(source, button(0, 0), face, []);
    expect(store.current).toBeUndefined();
  });

  it('moves the highlight past an item out of use', () => {
    store.present(source, button(0, 0), face, items);
    expect(store.moveHighlight(1, 0)).toBe(2);
    expect(store.current!.highlighted).toBe(2);
  });
});
