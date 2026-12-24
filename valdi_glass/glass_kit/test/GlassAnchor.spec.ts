import { GlassAnchor, GlassAnchors, anchorOfTap, anchorsPresenting, hangFrom, resizeDismisses } from 'glass_kit/src/GlassAnchor';
import 'jasmine/src/jasmine';

const BOUNDS = { width: 390, height: 800, top: 60, bottom: 90, side: 16 };
const CARD: GlassAnchor = { x: 200, y: 300, width: 170, height: 80 };
const PHONE = { width: 390, height: 800 };
const TURNED = { width: 800, height: 390 };

// A touch as the engine reports it for a finger at `screenX` from the left of a root `rootWidth`
// wide, on an element whose left edge is at `elementLeft` on screen: inside the element and
// inside the root, both counted from the leading edge.
function touchAt(screenX: number, elementLeft: number, elementWidth: number, rootWidth: number, rightToLeft: boolean) {
  const inElement = screenX - elementLeft;
  return rightToLeft
    ? { x: elementWidth - inElement, y: 10, absoluteX: rootWidth - screenX, absoluteY: 310 }
    : { x: inElement, y: 10, absoluteX: screenX, absoluteY: 310 };
}

// Where a surface with `left` and `width` is on screen, from the left, in a root `rootWidth` wide.
function onScreen(left: number, width: number, rootWidth: number, rightToLeft: boolean): number {
  return rightToLeft ? rootWidth - left - width : left;
}

describe('anchorOfTap', () => {
  it('finds the tapped element from where the touch is in it and in the root', () => {
    expect(anchorOfTap({ x: 30, y: 10, absoluteX: 230, absoluteY: 310 }, { width: 170, height: 80 })).toEqual(CARD);
  });

  it('finds the element from its leading edge in a right-to-left layout', () => {
    // The card is at 200 from the left of the screen; from the right of a 390 root that is 20.
    const tap = touchAt(230, 200, 170, 390, true);
    expect(anchorOfTap(tap, { width: 170, height: 80 })).toEqual({ ...CARD, x: 390 - 200 - 170 });
  });
});

describe('hangFrom', () => {
  it('hangs the surface under the anchor, right edges together', () => {
    expect(hangFrom(CARD, 216, 200, BOUNDS, 8)).toEqual({ left: 154, top: 388 });
  });

  it('puts a menu opened by a tap under the tapped element, trailing edges together, in both directions', () => {
    for (const rightToLeft of [false, true]) {
      const anchor = anchorOfTap(touchAt(230, 200, 170, 390, rightToLeft), { width: 170, height: 80 });
      const place = hangFrom(anchor, 150, 200, BOUNDS, 8);
      // The card covers 200 to 370 on screen. Its trailing edge is the right one left to right,
      // and the left one right to left.
      expect(onScreen(place.left, 150, 390, rightToLeft)).toBe(rightToLeft ? 200 : 370 - 150);
      expect(place.top).toBe(388);
    }
  });

  it('covers the same part of the screen in both directions when the margins decide', () => {
    for (const rightToLeft of [false, true]) {
      const anchor = anchorOfTap(touchAt(100, 10, 370, 390, rightToLeft), { width: 370, height: 80 });
      const place = hangFrom(anchor, 360, 200, BOUNDS, 8);
      const left = onScreen(place.left, 360, 390, rightToLeft);
      expect(left).toBeGreaterThanOrEqual(14);
      expect(left).toBeLessThanOrEqual(16);
    }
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
