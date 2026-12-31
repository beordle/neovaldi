import { GlassAnchorBounds } from 'glass_kit/src/GlassAnchor';

/** Where page chrome sits so that it clears the screen edges covered by system UI. */
export interface LayoutInsets {
  /** Top of the page content, of the banner, and bottom of the dock, clear of system UI. */
  contentTop: number;
  bannerTop: number;
  dockBottom: number;
  /** Height of the covered strip at the bottom: surfaces anchored there extend through it, their content stops above it. */
  bottomInset: number;
  /** Width of the covered strips at the sides, which page content and chrome stay out of. */
  leftInset: number;
  rightInset: number;
}

/** Margin between the page content and the sides of the screen, added to the side insets. */
export const PAGE_MARGIN = 16;
/** Height of the dock. */
export const DOCK_HEIGHT = 56;

/**
 * `safeAreaTop` and `safeAreaBottom` are the screen edges covered by system UI. A host that
 * does not report them leaves them undefined and gets a fixed allowance for a status bar;
 * a host that reports zero gets the plain margin.
 */
export function computeLayoutInsets(
  safeAreaTop?: number,
  safeAreaBottom?: number,
  safeAreaLeft?: number,
  safeAreaRight?: number,
): LayoutInsets {
  const bottomInset = safeAreaBottom ?? 0;
  return {
    contentTop: safeAreaTop === undefined ? 42 : Math.max(16, safeAreaTop + 10),
    bannerTop: safeAreaTop === undefined ? 38 : Math.max(12, safeAreaTop + 4),
    dockBottom: Math.max(18, bottomInset),
    bottomInset,
    leftInset: safeAreaLeft ?? 0,
    rightInset: safeAreaRight ?? 0,
  };
}

/** Gap a surface that floats above the dock keeps to the dock's top edge. */
export const DOCK_FLOAT_GAP = 8;

/**
 * The area a menu that hangs from a card stays on, on a screen `width` by `height`: clear of the
 * system UI and of the page margin, and, where the layout has a dock, of the dock: a menu that
 * would reach it hangs above its card instead (`hangFrom`).
 */
export function anchoredMenuBounds(insets: LayoutInsets, width: number, height: number, docked: boolean): GlassAnchorBounds {
  return {
    width,
    height,
    top: insets.contentTop,
    bottom: docked ? insets.dockBottom + DOCK_HEIGHT + DOCK_FLOAT_GAP : insets.dockBottom,
    side: PAGE_MARGIN + Math.max(insets.leftInset, insets.rightInset),
  };
}

/**
 * A surface narrower than this gets the phone layout. The desktop layout spends 596 points on its
 * sidebar, its fixed column and its gaps, and the column left over holds cards made for a phone,
 * 361 points wide at the least: below 960 it would squeeze them.
 */
export const COMPACT_MAX_WIDTH = 960;

/** Whether a surface this wide, in points, gets the phone layout; one of unknown width does not. */
export function isCompactWidth(width: number | undefined): boolean {
  return width !== undefined && width < COMPACT_MAX_WIDTH;
}
