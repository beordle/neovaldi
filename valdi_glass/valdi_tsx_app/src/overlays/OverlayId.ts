/** The overlays that take the screen one at a time. */
export type OverlayId =
  | 'sheet'
  | 'menu'
  | 'alert'
  | 'actionSheet'
  | 'previewMenu'
  | 'navDetail'
  | 'datePicker'
  | 'pullMenu';

/** Where the element that opened an overlay is, in points from the top left of the screen. */
export interface OverlayAnchor {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * The anchor a tap gives: the tapped element's frame on the screen. A touch reports where it is
 * inside its element and inside the root, and the difference of the two is the element's origin;
 * `size` is the element's, as its `onLayout` reported it.
 */
export function anchorOfTap(
  tap: { x: number; y: number; absoluteX: number; absoluteY: number },
  size: { width: number; height: number },
): OverlayAnchor {
  return { x: tap.absoluteX - tap.x, y: tap.absoluteY - tap.y, width: size.width, height: size.height };
}

/** The screen an anchored overlay has to stay on: its size, and the margins it keeps to the edges. */
export interface OverlayBounds {
  width: number;
  height: number;
  top: number;
  bottom: number;
  side: number;
}

/**
 * Where a surface `width` by `height` hangs from `anchor`: under it, its right edge on the
 * anchor's, moved only as far as it takes to stay inside `bounds`. Above the anchor when there
 * is no room under it.
 */
export function hangFrom(anchor: OverlayAnchor, width: number, height: number, bounds: OverlayBounds, gap: number): { left: number; top: number } {
  const left = Math.max(bounds.side, Math.min(anchor.x + anchor.width - width, bounds.width - bounds.side - width));
  const under = anchor.y + anchor.height + gap;
  const fitsUnder = under + height <= bounds.height - bounds.bottom;
  const above = anchor.y - gap - height;
  return { left, top: fitsUnder || above < bounds.top ? Math.max(bounds.top, Math.min(under, bounds.height - bounds.bottom - height)) : above };
}
