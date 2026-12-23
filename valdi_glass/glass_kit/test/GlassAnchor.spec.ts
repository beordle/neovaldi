import { GlassAnchor, GlassAnchors, anchorOfTap, anchorsPresenting, hangFrom, resizeDismisses } from 'glass_kit/src/GlassAnchor';
import 'jasmine/src/jasmine';

const BOUNDS = { width: 390, height: 800, top: 60, bottom: 90, side: 16 };
const CARD: GlassAnchor = { x: 200, y: 300, width: 170, height: 80 };
const PHONE = { width: 390, height: 800 };
const TURNED = { width: 800, height: 390 };

describe('anchorOfTap', () => {
  it('finds the tapped element from where the touch is in it and on the screen', () => {
    expect(anchorOfTap({ x: 30, y: 10, absoluteX: 230, absoluteY: 310 }, { width: 170, height: 80 })).toEqual(CARD);
  });
});

describe('hangFrom', () => {
  it('hangs the surface under the anchor, right edges together', () => {
    expect(hangFrom(CARD, 216, 200, BOUNDS, 8)).toEqual({ left: 154, top: 388 });
  });

  it('hangs the surface by its left edge in a right-to-left layout, and says where from the right', () => {
    // On the screen the surface is at 200, under the card's left edge; `left` counts from the right there.
    expect(hangFrom(CARD, 150, 200, BOUNDS, 8, true)).toEqual({ left: 390 - 200 - 150, top: 388 });
  });

  it('covers the same part of the screen in both directions when the margins decide', () => {
    const wide = { ...CARD, x: 10, width: 370 };
    const ltr = hangFrom(wide, 360, 200, BOUNDS, 8);
    const rtl = hangFrom(wide, 360, 200, BOUNDS, 8, true);
    // From the left of the screen: 14 either way, and the right-to-left `left` is its mirror.
    expect(ltr.left).toBe(16);
    expect(390 - rtl.left - 360).toBe(16);
  });

  it('keeps the surface inside the side margins in a right-to-left layout', () => {
    expect(390 - hangFrom({ ...CARD, x: 300 }, 216, 200, BOUNDS, 8, true).left - 216).toBe(390 - 16 - 216);
    expect(390 - hangFrom({ ...CARD, x: 0 }, 216, 200, BOUNDS, 8, true).left - 216).toBe(16);
  });

  it('keeps the surface inside the side margins', () => {
    expect(hangFrom({ ...CARD, x: 0, width: 100 }, 216, 200, BOUNDS, 8).left).toBe(16);
    expect(hangFrom({ ...CARD, x: 300, width: 170 }, 216, 200, BOUNDS, 8).left).toBe(390 - 16 - 216);
  });

  it('hangs the surface above the anchor when there is no room under it', () => {
    expect(hangFrom({ ...CARD, y: 560 }, 216, 200, BOUNDS, 8).top).toBe(560 - 8 - 200);
  });

  it('stays on the screen when there is room neither under nor above', () => {
    const place = hangFrom({ ...CARD, y: 200, height: 400 }, 216, 300, BOUNDS, 8);
    expect(place.top).toBe(800 - 90 - 300);
  });
});

describe('the anchors of presentations', () => {
  type Id = 'menu' | 'pullMenu';

  it('keep an anchor for its presentation while another is presented', () => {
    let anchors: GlassAnchors<Id> = {};
    anchors = anchorsPresenting(anchors, 'menu', CARD);
    const other = { ...CARD, y: 500 };
    anchors = anchorsPresenting(anchors, 'pullMenu', other);
    // The menu leaves where it hung, while the pull menu arrives where it hangs.
    expect(anchors.menu).toBe(CARD);
    expect(anchors.pullMenu).toBe(other);
  });

  it('drop the anchor of a presentation that is presented again without one', () => {
    let anchors: GlassAnchors<Id> = anchorsPresenting({}, 'pullMenu', CARD);
    anchors = anchorsPresenting(anchors, 'pullMenu', undefined);
    expect(anchors.pullMenu).toBeUndefined();
    expect('pullMenu' in anchors).toBe(false);
  });

  it('are the same object when presenting changes nothing', () => {
    const anchors: GlassAnchors<Id> = anchorsPresenting({}, 'menu', CARD);
    expect(anchorsPresenting(anchors, 'menu', CARD)).toBe(anchors);
    expect(anchorsPresenting(anchors, 'pullMenu', undefined)).toBe(anchors);
  });
});

describe('an overlay that is resized', () => {
  it('is dismissed when it is open and its content hangs from an anchor', () => {
    expect(resizeDismisses(true, true, PHONE, TURNED)).toBe(true);
    expect(resizeDismisses(true, true, PHONE, { width: 390, height: 760 })).toBe(true);
  });

  it('stays when its content is placed without an anchor', () => {
    expect(resizeDismisses(true, false, PHONE, TURNED)).toBe(false);
  });

  it('is left alone while it is closed', () => {
    expect(resizeDismisses(false, true, PHONE, TURNED)).toBe(false);
  });

  it('is not dismissed by its first measure, nor by a layout that changes nothing', () => {
    expect(resizeDismisses(true, true, { width: 0, height: 0 }, PHONE)).toBe(false);
    expect(resizeDismisses(true, true, PHONE, { ...PHONE })).toBe(false);
  });
});
