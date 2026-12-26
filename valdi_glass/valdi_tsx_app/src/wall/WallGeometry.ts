import { clamp } from 'glass_kit/src/GlassGeometry';
import { Point } from '../liquid/LiquidGeometry';

/** How a flat thing is held in space: which way it is turned, in degrees as `tiltX` and `tiltY` take them. */
export interface Pose {
  tiltX: number;
  tiltY: number;
}

export const FLAT: Pose = { tiltX: 0, tiltY: 0 };
/** The glass that shows around what is in a shell, in points. */
export const SHELL_RIM = 7;
/** How far the eye is from the screen, in points: the engine's own (`kEyeDistance` in tilt.hpp). */
export const EYE = 900;

/** How large something `away` points behind the screen looks. */
export const sizeAt = (away: number): number => EYE / (EYE + away);

/** How strongly a magnet of `reach` draws what is `distance` away, from 1 at its place: a dipole's fall, without the pole. */
export const pullAt = (distance: number, reach: number): number => (1 + (distance / reach) ** 2) ** -2;

export interface Drawn extends Pose {
  dx: number;
  dy: number;
  scale: number;
}

const MOST_TILT = 24;

/** What a finger at `finger` does to a cover whose middle is at `middle`: its near side sinks, it rises and leans over. */
export function drawnTo(finger: Point, middle: Point, reach: number): Drawn {
  const dx = finger.x - middle.x;
  const dy = finger.y - middle.y;
  const pull = pullAt(Math.hypot(dx, dy), reach);
  // u·pull is at most 0.325, where u = 1/√3.
  const lean = (MOST_TILT * pull) / 0.325 / reach;
  return {
    tiltX: clamp(-dy * lean, -MOST_TILT, MOST_TILT),
    tiltY: clamp(dx * lean, -MOST_TILT, MOST_TILT),
    dx: dx * 0.3 * pull,
    dy: dy * 0.3 * pull,
    scale: 1 + 0.24 * pull,
  };
}

/** How much larger what is in focus is than the rest. */
export const FOCUS_GROWTH = 0.62;

/** 1 at 0, falling evenly to 0 at a whole step away: of two next to each other, the two halves make one. */
const nearness = (steps: number): number => 0.5 + 0.5 * Math.cos(Math.PI * Math.min(1, Math.abs(steps)));
/** 1 as far as the next one, and 0 at the one after. */
const beside = (steps: number): number => nearness(Math.max(0, Math.abs(steps) - 1));

export interface Focused extends Pose {
  /** Its middle, from the middle of the screen. */
  x: number;
  y: number;
  scale: number;
  lift: number;
}

/**
 * Where a thing on a wall is that is `dx`, `dy` steps from the middle of the screen. The one in the
 * middle grows, those around it move out by as much, so that no two overlap at any time, and the wall
 * bends around who looks at it.
 */
export function inFocus(dx: number, dy: number, size: { width: number; height: number }, gap: number): Focused {
  const lift = nearness(dx) * nearness(dy);
  const room = FOCUS_GROWTH / 2;
  return {
    // Whole columns move, so that only those in one column can meet, and those move apart along it.
    x: dx * (size.width + gap) + clamp(dx, -1, 1) * size.width * room,
    y: dy * (size.height + gap) + clamp(dy, -1, 1) * beside(dx) * size.height * room,
    scale: 1 + FOCUS_GROWTH * lift,
    lift,
    tiltX: clamp(dy * 8, -30, 30),
    tiltY: clamp(-dx * 14, -30, 30),
  };
}

/** A place among whole numbers that clings to each of them, as a dial with stops does. */
export const clinging = (at: number): number => at - (Math.sin(2 * Math.PI * at) * 0.8) / (2 * Math.PI);

export interface Pole extends Point {
  north: boolean;
}

/** The field at `point`, from every pole as the square of the distance has it, kept finite at a pole. */
export function fieldAt(point: Point, poles: readonly Pole[]): Point {
  let x = 0;
  let y = 0;
  for (const pole of poles) {
    const dx = point.x - pole.x;
    const dy = point.y - pole.y;
    const push = (pole.north ? 1 : -1) / (dx * dx + dy * dy + 400) ** 1.5;
    x += dx * push;
    y += dy * push;
  }
  return { x, y };
}

/** A block of a chain: where its top left is, and whether it is turned over, its poles the other way. */
export interface Block extends Point {
  turned: boolean;
}

/** This near, two ends that attract snap together. */
export const SNAP = 24;
/** Pulled this far, two that hold part. */
export const TEAR = 44;

/**
 * Where a block held at `block` is drawn to by `others`, each `height` tall: under or over the
 * nearest one that it attracts, or off one that it repels. Undefined while none is near.
 */
export function snapped(block: Block, others: readonly Block[], height: number, reach = SNAP): Point | undefined {
  let best: Point | undefined;
  let nearest = Infinity;
  for (const other of others) {
    for (const side of [-1, 1]) {
      const place = { x: other.x, y: other.y + side * height };
      const distance = Math.hypot(block.x - place.x, block.y - place.y);
      const attracts = other.turned === block.turned;
      if (distance < nearest && distance < (attracts ? reach : reach * 2)) {
        nearest = distance;
        best = attracts ? place : { x: place.x, y: place.y + side * reach * 2 };
      }
    }
  }
  return best;
}

/** The blocks that hold together with block `from`, by the ends that touch, `from` with them. */
export function chainOf(blocks: readonly Block[], from: number, height: number): number[] {
  const chain = [from];
  for (const at of chain) {
    blocks.forEach((block, i) => {
      const { x, y } = blocks[at];
      if (!chain.includes(i) && Math.abs(block.x - x) < 1 && Math.abs(Math.abs(block.y - y) - height) < 1) {
        chain.push(i);
      }
    });
  }
  return chain;
}
