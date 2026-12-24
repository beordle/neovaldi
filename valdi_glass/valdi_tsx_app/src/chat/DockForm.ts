import { clamp } from 'glass_kit/src/GlassGeometry';

/**
 * What the bottom of the chat screen looks like:
 *
 * - `stacked`: the composer over the tab bar, two rows.
 * - `merged`: one row. The tab bar has shrunk to a disc showing the chosen tab, and the composer
 *   has come down beside it.
 * - `editing`: the composer alone, across the screen and above the keyboard.
 */
export type DockForm = 'stacked' | 'merged' | 'editing';

/** Where an element of the dock is: from the left and up from the bottom of the screen, in points. */
export interface DockFrame {
  left: number;
  bottom: number;
  width: number;
  height: number;
}

export interface DockLayout {
  composer: DockFrame;
  bar: DockFrame;
  /** The round button at the end of the tab bar's row. */
  accessory: DockFrame;
  /** How high above the bottom the dock's top edge is. */
  top: number;
}

/** What the dock is laid out in. */
export interface DockSpace {
  width: number;
  /** The strip at the bottom that system UI covers. */
  bottomInset: number;
  /** How much of the bottom the keyboard covers; 0 while it is hidden. */
  keyboardInset: number;
}

export const DOCK_MARGIN = 16;
/** The composer's height, and so the diameter of the disc that stands beside it. */
export const COMPOSER_HEIGHT = 52;
const BAR_HEIGHT = 60;
const ROW_GAP = 11;
const COLUMN_GAP = 8;
const KEYBOARD_GAP = 8;
const LEAST_BOTTOM = 20;

/**
 * The dock's frames in `form`. Every element has a frame in every form, so changing the form
 * inside an animation carries each from one to the other. The edges that stay put are what
 * makes it read as one thing changing shape: the bar keeps its left and bottom edges and the
 * composer its right edge, while the composer's left edge gives way to the disc.
 */
export function dockLayout(form: DockForm, space: DockSpace): DockLayout {
  const inner = Math.max(0, space.width - DOCK_MARGIN * 2);
  const end = DOCK_MARGIN + inner;
  const rest = Math.max(LEAST_BOTTOM, space.bottomInset);

  const disc: DockFrame = { left: DOCK_MARGIN, bottom: rest, width: COMPOSER_HEIGHT, height: COMPOSER_HEIGHT };
  const parked: DockFrame = { ...disc, left: end - COMPOSER_HEIGHT };

  if (form === 'stacked') {
    const composerBottom = rest + BAR_HEIGHT + ROW_GAP;
    return {
      composer: { left: DOCK_MARGIN, bottom: composerBottom, width: inner, height: COMPOSER_HEIGHT },
      bar: { left: DOCK_MARGIN, bottom: rest, width: inner - BAR_HEIGHT - COLUMN_GAP, height: BAR_HEIGHT },
      accessory: { left: end - BAR_HEIGHT, bottom: rest, width: BAR_HEIGHT, height: BAR_HEIGHT },
      top: composerBottom + COMPOSER_HEIGHT,
    };
  }
  if (form === 'merged') {
    const left = DOCK_MARGIN + COMPOSER_HEIGHT + COLUMN_GAP;
    return {
      composer: { left, bottom: rest, width: end - left, height: COMPOSER_HEIGHT },
      bar: disc,
      accessory: parked,
      top: rest + COMPOSER_HEIGHT,
    };
  }
  const bottom = space.keyboardInset > 0 ? space.keyboardInset + KEYBOARD_GAP : rest;
  return {
    composer: { left: DOCK_MARGIN, bottom, width: inner, height: COMPOSER_HEIGHT },
    bar: disc,
    accessory: parked,
    top: bottom + COMPOSER_HEIGHT,
  };
}

/** A tab's place inside the bar. */
export interface TabFrame {
  left: number;
  width: number;
}

/**
 * Where tab `index` of `count` is in a bar `barWidth` wide. In the merged bar the chosen tab has
 * the whole disc, and the others keep their share of what is left of the bar, so they are drawn
 * in with its edge as they fade.
 */
export function tabFrame(index: number, count: number, barWidth: number, padding: number, wholeBar: boolean): TabFrame {
  if (wholeBar) {
    return { left: 0, width: barWidth };
  }
  const width = Math.max(0, barWidth - padding * 2) / count;
  return { left: padding + index * width, width };
}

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
