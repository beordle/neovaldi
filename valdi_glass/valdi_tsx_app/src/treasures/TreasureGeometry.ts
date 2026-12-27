import { clamp } from 'glass_kit/src/GlassGeometry';
import { LiquidStage, Point } from '../liquid/LiquidGeometry';

export interface TreasurePlace extends Point {
  scale: number;
}

/** How a thing is turned, in degrees: about the horizontal, and about its upright. It goes round as often as it likes. */
export interface Turn {
  x: number;
  y: number;
}
export const FACING: Turn = { x: 0, y: 0 };

/** Degrees it turns for each point a finger goes. */
const TURN = 0.55;
const MOST_LEAN = 62;

/** `turn`, taken along by a finger that has gone `dx`, `dy` over the front of it. */
export const turnedOn = (turn: Turn, dx: number, dy: number): Turn => ({
  x: clamp(turn.x - dy * TURN * 0.8, -MOST_LEAN, MOST_LEAN),
  y: turn.y + dx * TURN,
});

/** Where it comes to rest: upright, with its front or its back to the eye, whichever is nearer. */
export const atRest = (turn: Turn): Turn => ({ x: 0, y: Math.round(turn.y / 180) * 180 });

/** The other side of what rests at `turn`. */
export const turnedOver = (turn: Turn): Turn => ({ x: 0, y: atRest(turn).y + 180 });

export const COLUMNS = 2;
/** What a shelf keeps free under it for the names. */
export const LABELS = 34;

/** Where thing `index` of `count` stands in the cabinet, and how large, if it is `size`. */
export function onShelf(index: number, count: number, size: { width: number; height: number }, stage: LiquidStage, foot: number): TreasurePlace & { shelf: number } {
  const rows = Math.ceil(count / COLUMNS);
  const width = stage.width / COLUMNS;
  const height = (stage.height - stage.top - foot) / rows;
  const row = Math.floor(index / COLUMNS);
  const shelf = stage.top + (row + 1) * height - LABELS;
  const scale = Math.min((width - 4) / size.width, (height - LABELS) / size.height);
  // It fills no more than four fifths of its size, and so stands lower than its frame ends.
  return { x: (index % COLUMNS + 0.5) * width, y: shelf - size.height * scale * 0.42, scale, shelf };
}
