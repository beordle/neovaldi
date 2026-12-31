import { clamp } from 'glass_kit/src/GlassGeometry';

/** From the left and top of the screen, in points. */
export interface Rect {
  left: number;
  top: number;
  width: number;
  height: number;
}

export interface Point {
  x: number;
  y: number;
}

/** What the drops move in. */
export interface LiquidStage {
  width: number;
  height: number;
  /** The strip at the bottom that system UI covers. */
  bottomInset: number;
  /** How much of the bottom the keyboard covers; 0 while it is hidden. */
  keyboardInset: number;
  /** How far the window goes on beyond the stage on each side, where it is wider. */
  outset?: number;
  /** Where the header ends. */
  top: number;
}

export const MARGIN = 16;
export const MOTHER_HEIGHT = 52;
const LEAST_BOTTOM = 20;

/**
 * Two glasses of a merge group grow a neck once they are this close: the shader's smooth minimum
 * (`smin_cubic_grad`, radius 28) reaches the middle of a gap of 28 / 3.
 */
export const NECK_REACH = 28 / 3;

/** The composer, which every other drop comes out of and goes back into. */
export function motherRect(stage: LiquidStage): Rect {
  const covered = stage.keyboardInset > 0 ? stage.keyboardInset + 8 : Math.max(LEAST_BOTTOM, stage.bottomInset);
  return {
    left: MARGIN,
    top: stage.height - covered - MOTHER_HEIGHT,
    width: Math.max(0, stage.width - MARGIN * 2),
    height: MOTHER_HEIGHT,
  };
}

/** How high what floats at the bottom of `stage` is, from what covers the bottom to a margin over `top`, where it starts. */
export const dockHeightOf = (stage: LiquidStage, top: number): number => stage.height - stage.keyboardInset - top + MARGIN;

export const rectAt = (x: number, y: number, width: number, height: number): Rect => ({
  left: x - width / 2,
  top: y - height / 2,
  width,
  height,
});

export const centreOf = (rect: Rect): Point => ({ x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 });

export const moved = (rect: Rect, dx: number, dy: number): Rect => ({ ...rect, left: rect.left + dx, top: rect.top + dy });

/** A drop out of sight: wholly inside `host`, near `x`, so far that it adds nothing one can see to the outline. */
export function insideOf(host: Rect, x = host.left + host.width / 2, size = 12): Rect {
  const room = Math.min(size, host.height - 8, host.width - 8);
  const reach = Math.max(0, host.width / 2 - host.height / 2);
  const middle = centreOf(host);
  return rectAt(clamp(x, middle.x - reach, middle.x + reach), middle.y, room, room);
}

/** A drop half out of the top of `host`, centred on `x`: a bump on its outline. */
export function bumpOn(host: Rect, x: number, width: number, rise = 26, height = 38): Rect {
  const half = width / 2;
  const middle = clamp(x, host.left + half + 8, host.left + host.width - half - 8);
  return { left: middle - half, top: host.top - rise, width, height };
}

/** A drop just let go of by the top of `host`: apart, but by less than a neck reaches. */
export function hangingOver(host: Rect, x: number, width: number, height: number): Rect {
  const bump = bumpOn(host, x, width);
  return { left: bump.left, top: host.top - height - 2, width, height };
}

/** The empty space between two drops; 0 if they touch. */
export function gapBetween(a: Rect, b: Rect): number {
  const x = Math.max(0, a.left - b.left - b.width, b.left - a.left - a.width);
  const y = Math.max(0, a.top - b.top - b.height, b.top - a.top - a.height);
  return Math.hypot(x, y);
}

/**
 * The beads that carry a neck further than the shader reaches: `count` drops on the line between
 * two points, thinner the longer the line is. A neck this long is about to break.
 */
export function neckBeads(from: Point, to: Point, count: number): Rect[] {
  const length = Math.hypot(to.x - from.x, to.y - from.y);
  const size = clamp(26 - length * 0.13, 9, 24);
  const beads: Rect[] = [];
  for (let i = 1; i <= count; i++) {
    const t = i / (count + 1);
    beads.push(rectAt(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, size, size));
  }
  return beads;
}

/** Width of a drop around `text` at 15 points, by the width of its characters. */
export function dropWidth(text: string, padding = 32): number {
  let width = padding;
  for (const char of text) {
    width += char.charCodeAt(0) > 0x2e80 ? 15 : 8.5;
  }
  return width;
}

/** `text` in at most `count` characters. */
export const shortened = (text: string, count: number): string =>
  text.length > count ? `${text.slice(0, count - 1)}…` : text;
