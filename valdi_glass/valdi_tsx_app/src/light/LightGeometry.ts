import { clamp } from 'glass_kit/src/GlassGeometry';
import { Point, Rect, rectAt } from '../liquid/LiquidGeometry';

const DEGREE = Math.PI / 180;

/** The direction from one point to another, as a beam takes it: in degrees, 0 to the right and 90 down. */
export const angleTo = (from: Point, to: Point): number => Math.atan2(to.y - from.y, to.x - from.x) / DEGREE;
export const distanceTo = (from: Point, to: Point): number => Math.hypot(to.x - from.x, to.y - from.y);

export const FIBRE_BEADS = 21;
/** A fibre pulled this long breaks. */
export const FIBRE_BREAK = 330;
const FIBRE_WIDTH = 24;

/**
 * The beads of a glass fibre that leaves `from` straight up and bends over to `to`. They stand so
 * close that they fuse into one rod.
 */
export function fibre(from: Point, to: Point): Rect[] {
  const bend = { x: from.x, y: Math.min(from.y - 40, (from.y + to.y) / 2 - 30) };
  const size = clamp(FIBRE_WIDTH - distanceTo(from, to) * 0.02, 15, FIBRE_WIDTH);
  return Array.from({ length: FIBRE_BEADS }, (_, i) => {
    const t = (i + 0.5) / FIBRE_BEADS;
    const u = 1 - t;
    return rectAt(
      u * u * from.x + 2 * u * t * bend.x + t * t * to.x,
      u * u * from.y + 2 * u * t * bend.y + t * t * to.y,
      size,
      size,
    );
  });
}

/** `whole` cut into `count` equal parts, those on the two sides of a cut `gap` apart. `cuts[i]` is between part i and i + 1. */
export function cutApart(whole: Rect, count: number, cuts: readonly boolean[], gap: number): Rect[][] {
  const made = cuts.filter(Boolean).length;
  const width = (whole.width - made * gap) / count;
  const pieces: Rect[][] = [[]];
  let left = whole.left;
  for (let i = 0; i < count; i++) {
    pieces[pieces.length - 1].push({ left, top: whole.top, width, height: whole.height });
    left += width;
    if (cuts[i]) {
      pieces.push([]);
      left += gap;
    }
  }
  return pieces;
}

/** The cut nearest to `x` that is not made yet; undefined when all are. */
export function nearestCut(whole: Rect, count: number, cuts: readonly boolean[], x: number): number | undefined {
  let nearest: number | undefined;
  let least = Infinity;
  for (let i = 0; i < count - 1; i++) {
    const away = Math.abs(whole.left + (whole.width * (i + 1)) / count - x);
    if (!cuts[i] && away < least) {
      nearest = i;
      least = away;
    }
  }
  return nearest;
}

/** Whether a finger that went from `y0` to `y1` has gone all the way over `rect`, but for a little at both ends. */
export function crossed(rect: Rect, y0: number, y1: number, slack = 16): boolean {
  return Math.min(y0, y1) < rect.top + slack && Math.max(y0, y1) > rect.top + rect.height - slack;
}

/** The rectangle around parts that lie side by side. */
export function around(parts: readonly Rect[]): Rect {
  const last = parts[parts.length - 1];
  return { ...parts[0], width: last.left + last.width - parts[0].left };
}
