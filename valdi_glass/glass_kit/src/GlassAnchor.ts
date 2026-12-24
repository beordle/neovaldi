/**
 * Where the element a surface hangs from is, in points from the top leading corner of the root:
 * the coordinates layout uses, in which `x` counts from the left of a left-to-right layout and
 * from the right of a right-to-left one. Every position an element is told (a touch's `x` and
 * `absoluteX`, an `onLayout` frame) and every position it sets (`left`) is counted this way, so
 * an anchor needs no converting on its way from the one to the other.
 */
export interface GlassAnchor {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * The anchor a tap gives: the tapped element's frame in the root. A touch reports where it is
 * inside its element and inside the root, both counted from the leading edge, and the
 * difference of the two is the element's origin; `size` is the element's, as its `onLayout`
 * reported it.
 */
export function anchorOfTap(
  tap: { x: number; y: number; absoluteX: number; absoluteY: number },
  size: { width: number; height: number },
): GlassAnchor {
  return { x: tap.absoluteX - tap.x, y: tap.absoluteY - tap.y, width: size.width, height: size.height };
}

/** The area an anchored surface has to stay on: its size, and the margins it keeps to the edges. */
export interface GlassAnchorBounds {
  width: number;
  height: number;
  top: number;
  bottom: number;
  side: number;
}

/**
 * Where a surface `width` by `height` hangs from `anchor`: under it, its trailing edge on the
 * anchor's, moved only as far as it takes to stay inside `bounds`. Above the anchor when there
 * is no room under it.
 *
 * `left` is the value of the surface's `left` attribute in an overlay that covers the root, as
 * wide as `bounds`. It is counted as the anchor is, from the leading edge, so the same
 * arithmetic serves both layout directions: the trailing edge is the far one in either.
 */
export function hangFrom(
  anchor: GlassAnchor,
  width: number,
  height: number,
  bounds: GlassAnchorBounds,
  gap: number,
): { left: number; top: number } {
  const aligned = anchor.x + anchor.width - width;
  const left = Math.max(bounds.side, Math.min(aligned, bounds.width - bounds.side - width));
  const under = anchor.y + anchor.height + gap;
  const fitsUnder = under + height <= bounds.height - bounds.bottom;
  const above = anchor.y - gap - height;
  return { left, top: fitsUnder || above < bounds.top ? Math.max(bounds.top, Math.min(under, bounds.height - bounds.bottom - height)) : above };
}

/**
 * The anchor each of a set of presentations was last presented with. An anchor is its
 * presentation's own from when it is presented until it is presented again, so the surface
 * stays where it hangs while it leaves, whatever is presented after it, and one presented
 * again without an anchor does not hang where it once did.
 */
export type GlassAnchors<Id extends string> = { readonly [K in Id]?: GlassAnchor };

/** `anchors` as `id` is presented with `anchor`, or with none: the same object if that is no change. */
export function anchorsPresenting<Id extends string>(
  anchors: GlassAnchors<Id>,
  id: Id,
  anchor: GlassAnchor | undefined,
): GlassAnchors<Id> {
  if (anchors[id] === anchor) {
    return anchors;
  }
  const next: { [K in Id]?: GlassAnchor } = { ...anchors };
  if (anchor === undefined) {
    delete next[id];
  } else {
    next[id] = anchor;
  }
  return next;
}

/**
 * Whether an overlay whose size went from `previous` to `next` is to be dismissed: an open one
 * whose content hangs from an anchor, since the anchor says where the element was in the old
 * layout and nothing says where it is in the new one. A platform menu is dismissed the same way
 * when its window is resized or turned. The first measure is not a change of size.
 */
export function resizeDismisses(
  open: boolean,
  anchored: boolean,
  previous: { width: number; height: number },
  next: { width: number; height: number },
): boolean {
  const measured = previous.width > 0 && previous.height > 0;
  return open && anchored && measured && (previous.width !== next.width || previous.height !== next.height);
}
