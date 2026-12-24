import 'jasmine/src/jasmine';
import { DOCK_MARGIN, DockScrollLatch, dockLayout, tabFrame } from 'valdi_tsx_app/src/chat/DockForm';

const SPACE = { width: 402, bottomInset: 34, keyboardInset: 0 };
const right = (frame: { left: number; width: number }): number => frame.left + frame.width;

describe('the layout of the chat dock', () => {
  const stacked = dockLayout('stacked', SPACE);
  const merged = dockLayout('merged', SPACE);

  it('stands the composer over the bar, and beside it once merged', () => {
    expect(stacked.composer.bottom).toBeGreaterThan(stacked.bar.bottom + stacked.bar.height);
    expect(merged.composer.bottom).toBe(merged.bar.bottom);
    expect(merged.composer.left).toBeGreaterThan(right(merged.bar));
    expect(merged.bar.width).toBe(merged.bar.height);
  });

  it('keeps the edges the change of shape turns on', () => {
    expect(merged.bar.left).toBe(stacked.bar.left);
    expect(merged.bar.bottom).toBe(stacked.bar.bottom);
    expect(right(merged.composer)).toBe(right(stacked.composer));
  });

  it('keeps every row inside the margins', () => {
    expect(right(stacked.accessory)).toBe(SPACE.width - DOCK_MARGIN);
    expect(right(stacked.bar)).toBeLessThan(stacked.accessory.left);
  });

  it('puts the composer alone above the keyboard while editing', () => {
    const editing = dockLayout('editing', { ...SPACE, keyboardInset: 300 });
    expect(editing.composer.width).toBe(SPACE.width - DOCK_MARGIN * 2);
    expect(editing.composer.bottom).toBeGreaterThan(300);
    // A keyboard of the desk covers nothing: the composer is at the bottom.
    expect(dockLayout('editing', SPACE).composer.bottom).toBe(SPACE.bottomInset);
  });

  it('gives the chosen tab the whole disc', () => {
    expect(tabFrame(2, 3, 52, 5, true)).toEqual({ left: 0, width: 52 });
    expect(right(tabFrame(2, 3, 302, 5, false))).toBeCloseTo(297, 5);
  });
});

describe('the scroll latch of the chat dock', () => {
  it('merges once the conversation is moved far enough toward older messages', () => {
    const latch = new DockScrollLatch(20);
    expect(latch.moved(500, 1000)).toBe('stacked');
    expect(latch.moved(485, 1000)).toBe('stacked');
    expect(latch.moved(479, 1000)).toBe('merged');
  });

  it('stacks again when moved back, counted from the furthest point', () => {
    const latch = new DockScrollLatch(20);
    [500, 470, 300].forEach(y => latch.moved(y, 1000));
    expect(latch.moved(318, 1000)).toBe('merged');
    expect(latch.moved(321, 1000)).toBe('stacked');
  });

  it('does not answer a tremble', () => {
    const latch = new DockScrollLatch(20);
    for (let i = 0; i < 50; i++) {
      expect(latch.moved(500 + (i % 2) * 15, 1000)).toBe('stacked');
    }
  });

  it('is stacked at the newest message and ignores the stretch past either end', () => {
    const latch = new DockScrollLatch(20);
    [1000, 1060, 1000].forEach(y => expect(latch.moved(y, 1000)).toBe('stacked'));
    [400, 0, -60].forEach(y => latch.moved(y, 1000));
    expect(latch.moved(0, 1000)).toBe('merged');
    latch.moved(990, 1000);
    expect(latch.moved(1000, 1000)).toBe('stacked');
  });

  it('counts from where the form was set by hand', () => {
    const latch = new DockScrollLatch(20);
    [500, 400].forEach(y => latch.moved(y, 1000));
    latch.settle(false);
    expect(latch.moved(390, 1000)).toBe('stacked');
    expect(latch.moved(379, 1000)).toBe('merged');
  });
});
