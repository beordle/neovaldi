import { clamp } from 'glass_kit/src/GlassGeometry';
import { LiquidStage, Point, Rect } from '../liquid/LiquidGeometry';

/** Where the middle of a sticker or a pack is, how large it is to its own size, and how it is turned, in radians. */
export interface StickerPlace extends Point {
  scale: number;
  rotation: number;
}

/** A sticker at its own size, in points, with the room around it that its picture has. */
export const STICKER = 120;
/** A pack at its own size, in points: as 2 to 3, which most pages and cards are printed in. */
export const POUCH = { width: 200, height: 300 };

/** Always the same number for `index`, anywhere from -1 to 1, with no pattern one can see. */
export function jitter(index: number, salt = 0): number {
  const wave = Math.sin((index + 1) * 127.1 + salt * 311.7) * 43758.5453;
  return (wave - Math.floor(wave)) * 2 - 1;
}

/** The middle of cell `index` of a grid of `columns` by `rows` that fills `rect`. */
export function cellAt(index: number, columns: number, rows: number, rect: Rect): Point {
  return {
    x: rect.left + (rect.width * ((index % columns) + 0.5)) / columns,
    y: rect.top + (rect.height * (Math.floor(index / columns) + 0.5)) / rows,
  };
}

/** Where pack `index` of nine lies on the table: in rows, but as someone put them there. */
export function onTable(index: number, stage: LiquidStage): StickerPlace {
  const bottom = Math.max(16, stage.bottomInset);
  const table = { left: 8, top: stage.top + 10, width: stage.width - 16, height: stage.height - stage.top - bottom - 10 };
  const { x, y } = cellAt(index, 3, 3, table);
  const scale = Math.min((table.width / 3 - 14) / POUCH.width, (table.height / 3 - 16) / POUCH.height);
  return { x: x + jitter(index) * 3, y: y + jitter(index, 1) * 4, scale, rotation: jitter(index, 2) * 0.055 };
}

/** Where sticker `index` that falls out of a pack comes to lie in `rect`: spread out, and none straight. */
export function spilled(index: number, count: number, rect: Rect): StickerPlace {
  const columns = 3;
  const rows = Math.ceil(count / columns);
  // The first go to the far end, so that those after them do not fly over them.
  const { x, y } = cellAt((index * 5 + 3) % (columns * rows), columns, rows, rect);
  const scale = Math.min(1.1, rect.width / columns / STICKER, rect.height / rows / STICKER) * 1.02;
  return { x: x + jitter(index, 3) * 10, y: y + jitter(index, 4) * 12, scale, rotation: jitter(index, 5) * 0.5 };
}

/** `place` moved by `dx`, `dy`, as far as `rect` lets it. */
export const heldIn = (place: Point, dx: number, dy: number, rect: Rect): Point => ({
  x: clamp(place.x + dx, rect.left, rect.left + rect.width),
  y: clamp(place.y + dy, rect.top, rect.top + rect.height),
});

/** The last of `places` that a finger at `at` is on, each `size` across at its own scale; undefined on none. */
export function topmostAt(at: Point, places: readonly (StickerPlace | undefined)[], size = STICKER): number | undefined {
  for (let i = places.length - 1; i >= 0; i--) {
    const place = places[i];
    if (place !== undefined && Math.hypot(at.x - place.x, at.y - place.y) < (size * place.scale) / 2) {
      return i;
    }
  }
  return undefined;
}

/** Counts how often something is shaken along a line: each time it turns back after at least `least` points. */
export class ShakeCounter {
  private turnedAt = 0;
  private furthest = 0;
  private way = 0;

  constructor(private readonly least = 22) {}

  begin(): void {
    this.turnedAt = this.furthest = this.way = 0;
  }

  /** Told where it is; whether that makes one more shake. */
  moveTo(at: number): boolean {
    if (this.way === 0) {
      if (Math.abs(at - this.turnedAt) < this.least) {
        return false;
      }
      this.way = Math.sign(at - this.turnedAt);
      this.furthest = at;
      return true;
    }
    if ((at - this.furthest) * this.way > 0) {
      this.furthest = at;
      return false;
    }
    if (Math.abs(at - this.furthest) < this.least) {
      return false;
    }
    this.way = -this.way;
    this.turnedAt = this.furthest;
    this.furthest = at;
    return true;
  }
}

/**
 * How a sticker comes off as a finger pulls it by `dx`, `dy`: how much of it is up, from 0 to 1, and
 * the side that is, as an angle: the one the finger goes away from.
 */
export function peeledBy(dx: number, dy: number, size: number): { fold: number; foldAngle: number } {
  return { fold: clamp(Math.hypot(dx, dy) / size, 0, 1), foldAngle: Math.atan2(-dy, -dx) };
}
/** Up this far, it comes off by itself. */
export const COMES_OFF = 0.62;
