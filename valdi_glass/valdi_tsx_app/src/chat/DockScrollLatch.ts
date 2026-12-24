import { clamp } from 'glass_kit/src/GlassGeometry';

/** How far the conversation is moved one way before the dock answers. */
export const DOCK_SCROLL_THRESHOLD = 20;
/** Within this of the newest message, the conversation is at its end. */
const END_SLACK = 2;

/**
 * Turns scrolling into the dock's form: moved toward older messages the rows merge, moved toward
 * newer ones, or at the newest, they stack again.
 *
 * The dock answers a deliberate movement and not a tremble: what counts is the distance from the
 * furthest point reached in the direction the present form belongs to, however many events it
 * takes. Stretching past an end is not movement, so the bounce back from it changes nothing.
 */
export class DockScrollLatch {
  private anchor: number | undefined;
  private position = 0;
  private merged = false;

  constructor(private readonly threshold = DOCK_SCROLL_THRESHOLD) {}

  /** The conversation is at `y` of at most `maxY`. Returns the form that asks for. */
  moved(y: number, maxY: number): 'stacked' | 'merged' {
    const end = Math.max(0, maxY);
    const position = clamp(y, 0, end);
    this.position = position;
    const anchor = this.anchor ?? position;
    if (this.merged) {
      this.anchor = Math.min(anchor, position);
      if (position - this.anchor > this.threshold || position >= end - END_SLACK) {
        this.settle(false);
      }
    } else {
      this.anchor = Math.max(anchor, position);
      if (this.anchor - position > this.threshold && position < end - END_SLACK) {
        this.settle(true);
      }
    }
    return this.merged ? 'merged' : 'stacked';
  }

  /** The form was changed by something other than scrolling: movement counts from here. */
  settle(merged: boolean): void {
    this.merged = merged;
    this.anchor = this.position;
  }
}
