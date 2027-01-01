import { placeBeside } from 'glass_kit/src/GlassAnchor';
import { GlassTooltipStore, TOOLTIP_DELAY_MS, TOOLTIP_WARM_MS } from 'glass_kit/src/GlassTooltipStore';
import 'jasmine/src/jasmine';

const BOUNDS = { width: 400, height: 800, top: 50, bottom: 30, side: 12 };
const ANCHOR = { x: 180, y: 300, width: 40, height: 40 };

describe('placeBeside', () => {
  it('stands on the side asked for, centred on the anchor', () => {
    expect(placeBeside(ANCHOR, 100, 30, BOUNDS, 8, 'top')).toEqual({ left: 150, top: 262, side: 'top' });
    expect(placeBeside(ANCHOR, 100, 30, BOUNDS, 8, 'bottom')).toEqual({ left: 150, top: 348, side: 'bottom' });
    expect(placeBeside(ANCHOR, 100, 30, BOUNDS, 8, 'leading')).toEqual({ left: 72, top: 305, side: 'leading' });
    expect(placeBeside(ANCHOR, 100, 30, BOUNDS, 8, 'trailing')).toEqual({ left: 228, top: 305, side: 'trailing' });
  });

  it('goes to the other side where there is no room', () => {
    expect(placeBeside({ ...ANCHOR, y: 60 }, 100, 30, BOUNDS, 8, 'top').side).toBe('bottom');
    expect(placeBeside({ ...ANCHOR, x: 350 }, 100, 30, BOUNDS, 8, 'trailing').side).toBe('leading');
  });

  it('keeps its side, inside the bounds, when neither has room', () => {
    expect(placeBeside(ANCHOR, 300, 30, BOUNDS, 8, 'trailing')).toEqual({ left: 88, top: 305, side: 'trailing' });
  });

  it('moves along the anchor to stay inside the bounds', () => {
    expect(placeBeside({ ...ANCHOR, x: 0 }, 100, 30, BOUNDS, 8, 'top').left).toBe(12);
    expect(placeBeside({ ...ANCHOR, x: 360 }, 100, 30, BOUNDS, 8, 'top').left).toBe(288);
  });
});

describe('GlassTooltipStore', () => {
  const content = { text: 'a' };

  it('makes the pointer wait, and not again along a row of controls', () => {
    let now = 1000;
    const store = new GlassTooltipStore(() => now);
    const [first, second] = [{}, {}];
    expect(store.delay).toBe(TOOLTIP_DELAY_MS);
    store.present(first, content, ANCHOR);
    expect(store.delay).toBe(0);
    store.present(second, content, ANCHOR);
    expect(store.isOpenFor(first)).toBe(false);
    store.dismiss(first);
    expect(store.isOpenFor(second)).toBe(true);
    store.dismiss(second);
    now += TOOLTIP_WARM_MS - 1;
    expect(store.delay).toBe(0);
    now += 1;
    expect(store.delay).toBe(TOOLTIP_DELAY_MS);
  });

  it('tells its host of a change only while the tooltip shows and says something else', () => {
    const store = new GlassTooltipStore(() => 0);
    const owner = {};
    store.present(owner, content, ANCHOR);
    let told = 0;
    store.subscribe(() => told++);
    store.update(owner, { text: 'a' });
    store.update({}, { text: 'b' });
    expect(told).toBe(0);
    store.update(owner, { text: 'b' });
    expect(told).toBe(1);
    expect(store.current?.anchor).toEqual(ANCHOR);
  });
});
