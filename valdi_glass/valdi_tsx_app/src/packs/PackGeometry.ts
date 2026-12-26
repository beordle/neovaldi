import { clamp } from 'glass_kit/src/GlassGeometry';
import { Point, Rect } from '../liquid/LiquidGeometry';

/** Ways a pack is opened (`opening` of the effect card_pack). */
export type PackOpeningWay = 'tear' | 'slash' | 'burst' | 'burn' | 'peel';

/** The wrapper's sides, and a card's: height to width. */
export const PACK_TALL = 1.5;
export const CARD_TALL = 1.4;
/** How many times the pack its effect is, each way: the rest is for what flies off (`room` of the effect). */
export const PACK_ROOM = 1.8;
/** How far the tear has come across when the strip comes off by itself (`tear` of the effect). */
const TORN = 0.65;
/** Where the peeled sheet goes, from the top right corner, and how far it is to the other one in widths (`peel`). */
const PEEL = { x: -0.717, y: 0.697 };
const PEEL_LENGTH = PEEL.y * PACK_TALL - PEEL.x;
/** A swipe this long cuts, in points. */
const SLASH_TRAVEL = 64;

export interface PackStage {
  middle: Point;
  packWidth: number;
  cardWidth: number;
}

/** The pack and the cards in the middle of what the header and the button at the bottom leave. */
export function packStage(area: Rect): PackStage {
  const packWidth = Math.min(area.width * 0.62, area.height / PACK_TALL * 0.82, 270);
  return {
    middle: { x: area.left + area.width / 2, y: area.top + area.height / 2 },
    packWidth,
    cardWidth: Math.min(packWidth * 1.14, area.height / CARD_TALL * 0.88),
  };
}

export const around = (middle: Point, width: number, height: number): Rect => ({
  left: middle.x - width / 2,
  top: middle.y - height / 2,
  width,
  height,
});

/** A point of the stage as the effect takes it, 0 to 1 across its box, held to the pack. */
export function onPack({ middle, packWidth }: PackStage, at: Point): Point {
  const x = clamp((at.x - middle.x) / packWidth, -0.5, 0.5);
  const y = clamp((at.y - middle.y) / (packWidth * PACK_TALL), -0.5, 0.5);
  return { x: 0.5 + x / PACK_ROOM, y: 0.5 + y / PACK_ROOM };
}

/** How far a finger that has gone `dx`, `dy` has opened a pack that follows it, 0 to 1 of the effect's `progress`. */
export function openedBy(way: PackOpeningWay, dx: number, dy: number, packWidth: number): number {
  switch (way) {
    case 'tear':
      return clamp(dx / (packWidth * 0.92), 0, 1) * TORN;
    case 'peel':
      // The corner stays under the finger: it goes twice as far as the fold.
      return clamp((dx * PEEL.x + dy * PEEL.y) / (2 * packWidth * PEEL_LENGTH), 0, 1);
    default:
      return 0;
  }
}

/** Whether a pack opened that far goes on by itself when it is let go. */
export function goesOn(way: PackOpeningWay, progress: number): boolean {
  return progress >= (way === 'tear' ? TORN * 0.55 : 0.13);
}

/** Whether it need not even be let go. */
export const cameOff = (way: PackOpeningWay, progress: number): boolean => progress >= (way === 'tear' ? TORN * 0.98 : 0.34);

export const cuts = (dx: number, dy: number): boolean => Math.hypot(dx, dy) >= SLASH_TRAVEL;

/** Where a card that was let go flies to, and how it turns: the way it was thrown, out of the stage. */
export function thrown(dx: number, dy: number, reach: number): { x: number; y: number; turn: number } {
  const length = Math.hypot(dx, dy);
  const way = length < 1 ? { x: 0.8, y: -0.6 } : { x: dx / length, y: dy / length };
  return { x: way.x * reach, y: way.y * reach, turn: way.x * 0.7 };
}
