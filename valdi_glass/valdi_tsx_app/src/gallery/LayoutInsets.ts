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
