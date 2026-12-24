import { clamp } from 'glass_kit/src/GlassGeometry';
import { centreOf, insideOf, MARGIN, neckBeads, Point, Rect, rectAt } from '../liquid/LiquidGeometry';

/** How many beads carry a neck that is pulled longer than two glasses reach by themselves. */
export const TETHER_BEADS = 5;
/** A neck pulled this long breaks. */
export const TETHER_BREAK = 118;

/** The beads between `from` and the middle of `drop`; inside the drop once the neck is broken. */
export function tether(from: Point, drop: Rect, broken: boolean): Rect[] {
  const beads = neckBeads(from, centreOf(drop), TETHER_BEADS);
  return broken ? beads.map(() => hiddenIn(drop)) : beads;
}

export type Side = 'left' | 'right';

export const BALL = 58;
/** How far from the edge the middle of a ball at rest is: a good part of it has sunk in. */
const SUNK = 16;

export const edgeOf = (side: Side, width: number): number => (side === 'left' ? 0 : width);
export const sideNear = (x: number, width: number): Side => (x < width / 2 ? 'left' : 'right');
export const ballAtRest = (side: Side, width: number): number => (side === 'left' ? SUNK : width - SUNK);

/** The glass along the edge, which swells toward a ball that is near. */
export function edgeSwell(ball: Point, width: number): Rect {
  const side = sideNear(ball.x, width);
  const near = 1 - clamp(Math.abs(ball.x - edgeOf(side, width)) / TETHER_BREAK, 0, 1);
  const out = 1 + 9 * near;
  return { left: side === 'left' ? 0 : width - out, top: ball.y - 20 - 34 * near, width: out, height: 40 + 68 * near };
}

/** Where `count` drops go around a ball that opens at `side`: a half circle away from the edge. */
export function halfCircle(ball: Point, side: Side, count: number, radius: number): Point[] {
  return Array.from({ length: count }, (_, i) => {
    const angle = count === 1 ? 0 : -Math.PI / 2 + (Math.PI * i) / (count - 1);
    const away = side === 'left' ? 1 : -1;
    return { x: ball.x + Math.cos(angle) * radius * away, y: ball.y + Math.sin(angle) * radius };
  });
}

/** Where `count` petals are around `middle`, the first straight up. */
export function petals(middle: Point, count: number, radius: number): Point[] {
  return Array.from({ length: count }, (_, i) => {
    const angle = -Math.PI / 2 + (Math.PI * 2 * i) / count;
    return { x: middle.x + Math.cos(angle) * radius, y: middle.y + Math.sin(angle) * radius };
  });
}

/** The petal a finger that went `dx`, `dy` from the middle points at; undefined while it has not gone far. */
export function petalAt(dx: number, dy: number, count: number, least = 34): number | undefined {
  if (Math.hypot(dx, dy) < least) {
    return undefined;
  }
  const turn = (Math.atan2(dy, dx) + Math.PI / 2) / (Math.PI * 2);
  return ((Math.round(turn * count) % count) + count) % count;
}

export const ISLAND_HEIGHT = 44;
export const ISLAND_OPEN_HEIGHT = 128;
const ISLAND_WIDTH = 186;
/** Less than a neck reaches, so the drops beside the island hang on to it. */
const ISLAND_GAP = 5;

/** The island and the drops that have parted from it, together in the middle of the screen. */
export function islandLayout(width: number, top: number, others: number, open: boolean): { island: Rect; drops: Rect[] } {
  const size = ISLAND_HEIGHT;
  const row = others * (size + ISLAND_GAP);
  if (open) {
    const island = { left: MARGIN, top, width: width - MARGIN * 2, height: ISLAND_OPEN_HEIGHT };
    const start = width / 2 - (row - ISLAND_GAP) / 2;
    return {
      island,
      drops: Array.from({ length: others }, (_, i) => ({
        left: start + i * (size + ISLAND_GAP),
        top: top + ISLAND_OPEN_HEIGHT + ISLAND_GAP,
        width: size,
        height: size,
      })),
    };
  }
  const left = (width - ISLAND_WIDTH - row) / 2;
  return {
    island: { left, top, width: ISLAND_WIDTH, height: size },
    drops: Array.from({ length: others }, (_, i) => ({
      left: left + ISLAND_WIDTH + ISLAND_GAP + i * (size + ISLAND_GAP),
      top,
      width: size,
      height: size,
    })),
  };
}

/** A drop hidden in the middle of `host`. It has no size, as several of any size would swell a thin host. */
export const hiddenIn = (host: Rect): Rect => insideOf(host, undefined, 0);

/** A round drop of `size` around `point`. */
export const dropAt = ({ x, y }: Point, size: number): Rect => rectAt(x, y, size, size);
