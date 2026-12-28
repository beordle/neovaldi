import { clamp } from 'glass_kit/src/GlassGeometry';
import { LiquidStage, Point, Rect } from '../liquid/LiquidGeometry';

/** Kept free round every piece for its shadow, in points. */
export const ROOM = 24;

/** Where the lamp is for a finger at `finger`: as far off its place as the finger is off the middle. */
export const lampAt = (finger: Point, stage: LiquidStage): Point => ({
  x: clamp((finger.x / Math.max(stage.width, 1)) * 2 - 1, -1, 1),
  y: clamp((finger.y / Math.max(stage.height, 1)) * 2 - 1, -1, 1),
});

const COLUMNS = 2;
const GAP = 16;
/** Rows stand no further apart than this. */
const MOST_GAP = 26;

/** Where tile `index` of `count` things of the shape of `size` is, two in a row, all in sight and as large as they can be. */
export function tileAt(index: number, count: number, size: { width: number; height: number }, stage: LiquidStage, foot: number): Rect & { scale: number } {
  const rows = Math.ceil(count / COLUMNS);
  const high = stage.height - stage.top - foot;
  const scale = Math.min((stage.width - GAP * (COLUMNS + 1)) / COLUMNS / size.width, (high - GAP * (rows + 1)) / rows / size.height);
  const width = size.width * scale;
  const height = size.height * scale;
  const across = (stage.width - width * COLUMNS) / (COLUMNS + 1);
  const down = Math.min((high - height * rows) / (rows + 1), MOST_GAP);
  const top = stage.top + (high - height * rows - down * (rows - 1)) / 2;
  return { left: across + (index % COLUMNS) * (width + across), top: top + Math.floor(index / COLUMNS) * (height + down), width, height, scale };
}
