import { Point, Rect } from '../liquid/LiquidGeometry';

const DEGREE = Math.PI / 180;

/** The direction from one point to another, as a beam takes it: in degrees, 0 to the right and 90 down. */
export const angleTo = (from: Point, to: Point): number => Math.atan2(to.y - from.y, to.x - from.x) / DEGREE;
export const distanceTo = (from: Point, to: Point): number => Math.hypot(to.x - from.x, to.y - from.y);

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
