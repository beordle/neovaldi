import { observeFocusIndicator } from 'glass_kit/src/GlassHostBridge';
import { GlassStore } from './GlassStore';

/** The control that has keyboard focus, as the host reports it: where it is and how round. */
export interface GlassFocusFrame {
  /** In points, from the top left of the app's root. */
  x: number;
  y: number;
  width: number;
  height: number;
  /** The control's own corner radius. */
  cornerRadius: number;
}

/** How far outside the focused control the ring's inner edge runs, in points. */
export const FOCUS_RING_GAP = 2;
/** How thick the ring is, in points. */
export const FOCUS_RING_WIDTH = 2;

/** Where a ring is drawn: the frame and corner radius of its outer edge. */
export interface GlassFocusRingGeometry {
  left: number;
  top: number;
  width: number;
  height: number;
  borderRadius: number;
}

/**
 * The ring around `frame`: `gap` points clear of the control all round, `width` thick, and
 * concentric with the control's corners, so a capsule gets a capsule and a card a rounded
 * rectangle. A square control gets the least rounding a ring looks drawn with, not none.
 */
export function focusRingGeometry(
  frame: GlassFocusFrame,
  gap: number = FOCUS_RING_GAP,
  width: number = FOCUS_RING_WIDTH,
): GlassFocusRingGeometry {
  const outset = gap + width;
  const ringWidth = frame.width + outset * 2;
  const ringHeight = frame.height + outset * 2;
  // No rounder than a capsule of the control's own size, whatever radius it was given.
  const controlRadius = Math.max(0, Math.min(frame.cornerRadius, frame.width / 2, frame.height / 2));
  return {
    left: frame.x - outset,
    top: frame.y - outset,
    width: ringWidth,
    height: ringHeight,
    borderRadius: Math.min(Math.max(controlRadius + outset, outset + 2), ringWidth / 2, ringHeight / 2),
  };
}

/**
 * The control that shows keyboard focus, undefined while none does. The app's own, `glassFocus`,
 * is kept current by the host: it follows the control as the page scrolls and is laid out
 * again, and goes when a pointer is used instead of a key.
 */
export class GlassFocusStore extends GlassStore<GlassFocusFrame | undefined> {
  constructor() {
    super(undefined);
  }

  /** Sets the focused control, keeping the current value when nothing in it changed. */
  report(frame: GlassFocusFrame | undefined): void {
    const current = this.current;
    if (
      frame !== undefined &&
      current !== undefined &&
      frame.x === current.x &&
      frame.y === current.y &&
      frame.width === current.width &&
      frame.height === current.height &&
      frame.cornerRadius === current.cornerRadius
    ) {
      return;
    }
    this.set(frame);
  }
}

/** The keyboard focus of this app: one, since there is one keyboard. */
export const glassFocus = new GlassFocusStore();

let followingHost = false;

/**
 * Has the host report its keyboard focus to `glassFocus`, and returns `glassFocus`. Called by
 * whatever draws the focus; harmless when repeated. The host has one observer, so this is the
 * only store it reports to.
 */
export function followHostFocus(): GlassFocusStore {
  if (!followingHost) {
    followingHost = true;
    observeFocusIndicator?.((visible, x, y, width, height, cornerRadius) => {
      glassFocus.report(visible ? { x, y, width, height, cornerRadius } : undefined);
    });
  }
  return glassFocus;
}
