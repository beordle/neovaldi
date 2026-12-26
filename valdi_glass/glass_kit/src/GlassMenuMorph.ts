import { GlassAnchor, GlassAnchorBounds } from './GlassAnchor';

/** A rectangle in points from the top leading corner of the root. */
export interface MorphFrame {
  left: number;
  top: number;
  width: number;
  height: number;
}

/** How something drawn at the menu's size is placed to appear at another. */
export interface MorphPose {
  scale: number;
  translationX: number;
  translationY: number;
  opacity: number;
  /** How far out of focus it is, in points. */
  blur: number;
}

/**
 * The corner radius a menu starts to grow from. It is more than half of any button, so the
 * button is still a pill, and on the way from here to the radius of the panel the glass is
 * rounder than either: it swells before it becomes a card.
 */
export const MORPH_ROUND_RADIUS = 96;
/** How far out of focus the rows are in the button, and the button's icon in the menu. */
const ROWS_BLUR = 5;
const FACE_BLUR = 8;
/** Where in the menu the button's icon ends up, down from the top. */
const FACE_HEIGHT_SHARE = 0.4;

/**
 * Where a menu `width` by `height` lies when it has grown from `anchor`: over it, a corner of
 * the menu on the same corner of the anchor. It grows down and toward the trailing edge, and the
 * other way where there is no room, and is moved only as far as it takes to stay in `bounds`.
 */
export function growFrom(anchor: GlassAnchor, width: number, height: number, bounds: GlassAnchorBounds): MorphFrame {
  const place = (from: number, extent: number, size: number, least: number, most: number): number => {
    const onward = from;
    const back = from + extent - size;
    const start = onward + size <= most || back < least ? onward : back;
    return Math.max(least, Math.min(start, most - size));
  };
  return {
    left: place(anchor.x, anchor.width, width, bounds.side, bounds.width - bounds.side),
    top: place(anchor.y, anchor.height, height, bounds.top, bounds.height - bounds.bottom),
    width,
    height,
  };
}

/**
 * The rows of a menu, laid out once at its full size: in the button they are the whole menu made
 * as small as the button is narrow, out of focus and not to be seen. An element scales about its
 * middle, so it is moved to keep its top leading corner on that of the glass. Everything here is
 * animated by the spring that moves the glass, so the rows are as wide as the glass at any time.
 */
export function rowsPose(open: boolean, anchor: GlassAnchor, frame: MorphFrame): MorphPose {
  const scale = open ? 1 : anchor.width / frame.width;
  return {
    scale,
    translationX: (frame.width * (scale - 1)) / 2,
    translationY: (frame.height * (scale - 1)) / 2,
    opacity: open ? 1 : 0,
    blur: open ? 0 : ROWS_BLUR,
  };
}

/**
 * The icon of the button, `size` points and laid out in its middle: it grows with the glass and
 * goes out of focus and out of sight on the way.
 */
export function facePose(open: boolean, anchor: GlassAnchor, frame: MorphFrame): MorphPose {
  return {
    scale: open ? frame.width / anchor.width : 1,
    translationX: open ? (frame.width - anchor.width) / 2 : 0,
    translationY: open ? frame.height * FACE_HEIGHT_SHARE - anchor.height / 2 : 0,
    opacity: open ? 0 : 1,
    blur: open ? FACE_BLUR : 0,
  };
}
