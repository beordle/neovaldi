import { clamp } from 'glass_kit/src/GlassGeometry';

/**
 * Turns the movement of the conversation into how quiet the dock is: 0 with everything out, 1
 * drawn back for reading. Stretching past an end is not movement, so the bounce back from it
 * changes nothing, and at the newest message the dock is always out.
 */
export interface DockScroll {
  /** The conversation is at `y` of at most `maxY`. */
  moved(y: number, maxY: number): number;
  /** The conversation came to rest. */
  rested(): number;
  /** The dock was changed by something other than scrolling: movement counts from here. */
  settle(quiet: number): void;
}

/** How far the conversation is moved one way before the dock answers. */
export const DOCK_SCROLL_THRESHOLD = 20;
/** Within this of the newest message, the conversation is at its end. */
const END_SLACK = 2;

/**
 * Quiet or not, switched by a deliberate movement and not by a tremble: what counts is the
 * distance from the furthest point reached in the direction the present form belongs to, however
 * many events it takes.
 */
export class DockScrollLatch implements DockScroll {
  private anchor: number | undefined;
  private position = 0;
  private quiet = false;

  constructor(private readonly threshold = DOCK_SCROLL_THRESHOLD) {}

  moved(y: number, maxY: number): number {
    const end = Math.max(0, maxY);
    const position = clamp(y, 0, end);
    this.position = position;
    const anchor = this.anchor ?? position;
    if (this.quiet) {
      this.anchor = Math.min(anchor, position);
      if (position - this.anchor > this.threshold || position >= end - END_SLACK) {
        this.settle(0);
      }
    } else {
      this.anchor = Math.max(anchor, position);
      if (this.anchor - position > this.threshold && position < end - END_SLACK) {
        this.settle(1);
      }
    }
    return this.rested();
  }

  rested(): number {
    return this.quiet ? 1 : 0;
  }

  settle(quiet: number): void {
    this.quiet = quiet >= 0.5;
    this.anchor = this.position;
  }
}

/** How far the conversation is moved to take the dock the whole way with it. */
export const DOCK_FOLLOW_TRAVEL = 96;

/**
 * The dock on the finger: every point the conversation moves takes it a part of the way, and back
 * again. Let go between, it goes to whichever form is nearer. Coming to the newest message it is
 * brought out over the last stretch, so nothing is left to jump at the end.
 */
export class DockScrollFollower implements DockScroll {
  private position: number | undefined;
  private room = 1;
  private quiet = 0;

  constructor(private readonly travel = DOCK_FOLLOW_TRAVEL) {}

  moved(y: number, maxY: number): number {
    const end = Math.max(0, maxY);
    const position = clamp(y, 0, end);
    const before = this.position ?? position;
    this.position = position;
    this.room = clamp((end - position) / this.travel, 0, 1);
    this.quiet = clamp(this.quiet + (before - position) / this.travel, 0, this.room);
    return this.quiet;
  }

  rested(): number {
    this.quiet = this.quiet >= 0.5 && this.room >= 1 ? 1 : 0;
    return this.quiet;
  }

  settle(quiet: number): void {
    this.quiet = quiet;
  }
}
