import { hangFrom } from 'glass_kit/src/GlassAnchor';
import 'jasmine/src/jasmine';
import { COMPACT_MAX_WIDTH, DOCK_HEIGHT, anchoredMenuBounds, computeLayoutInsets, isCompactWidth } from 'valdi_tsx_app/src/gallery/LayoutInsets';

// A phone: 393 by 852, nothing covered at the bottom, so the dock sits 18 points above the edge.
const INSETS = computeLayoutInsets(0, 0, 0, 0);
const SCREEN = { width: 393, height: 852 };
const DOCK_TOP = SCREEN.height - INSETS.dockBottom - DOCK_HEIGHT;
/** The card a menu hangs from, low on the page: a menu under it would reach the dock. */
const LOW_CARD = { x: 201, y: 530, width: 176, height: 68 };
const MENU = { width: 216, height: 190 };

describe('the area an anchored menu stays on', () => {
  it('ends above the dock where the layout has one', () => {
    const bounds = anchoredMenuBounds(INSETS, SCREEN.width, SCREEN.height, true);
    expect(SCREEN.height - bounds.bottom).toBeLessThan(DOCK_TOP);
  });

  it('ends at the bottom margin where the layout has no dock', () => {
    const bounds = anchoredMenuBounds(INSETS, SCREEN.width, SCREEN.height, false);
    expect(bounds.bottom).toBe(INSETS.dockBottom);
  });

  it('hangs a menu that would reach the dock above its card', () => {
    const bounds = anchoredMenuBounds(INSETS, SCREEN.width, SCREEN.height, true);
    const place = hangFrom(LOW_CARD, MENU.width, MENU.height, bounds, 8);
    expect(place.top + MENU.height).toBeLessThanOrEqual(LOW_CARD.y);
    expect(place.top + MENU.height).toBeLessThan(DOCK_TOP);
  });

  it('keeps the side margin and the insets beside it', () => {
    const bounds = anchoredMenuBounds(computeLayoutInsets(0, 0, 44, 0), SCREEN.width, SCREEN.height, true);
    expect(bounds.side).toBe(16 + 44);
  });
});

describe('the layout a width gets', () => {
  it('is the phone one below the narrowest the desktop one has room in', () => {
    expect(isCompactWidth(393)).toBe(true);
    expect(isCompactWidth(COMPACT_MAX_WIDTH - 1)).toBe(true);
    expect(isCompactWidth(COMPACT_MAX_WIDTH)).toBe(false);
  });
});
