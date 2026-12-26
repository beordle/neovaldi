import { clamp } from 'glass_kit/src/GlassGeometry';
import { LiquidStage, Point } from '../liquid/LiquidGeometry';
import { CARD } from './Cards';

/** Where the middle of a card is, how large it is to its own size, and how it is turned on the screen, in radians. */
export interface CardPlace extends Point {
  scale: number;
  rotation: number;
}

/** The middle of what the header leaves of the stage. */
export const middleOf = (stage: LiquidStage): Point => ({ x: stage.width / 2, y: stage.top + (stage.height - stage.top) / 2 });

/** The hand is held at a point this far under its cards. */
const HAND_REACH = 520;
const HAND_STEP = 0.088;
/** What the card that is picked has its neighbours move aside, in radians. */
const HAND_ROOM = 0.05;
const HAND_SCALE = 0.62;

/** Card `index` of a hand of `count`, whose middle card would be at `middle`, while card `picked` is raised. */
export function inHand(index: number, count: number, picked: number, middle: Point): CardPlace {
  const angle = (index - (count - 1) / 2) * HAND_STEP + Math.sign(index - picked) * HAND_ROOM;
  const raised = index === picked;
  const reach = HAND_REACH + (raised ? 62 : 0);
  return {
    x: middle.x + Math.sin(angle) * reach,
    y: middle.y + HAND_REACH - Math.cos(angle) * reach,
    scale: raised ? HAND_SCALE * 1.18 : HAND_SCALE,
    rotation: angle,
  };
}

/** The card of a hand a finger at `finger` points to. */
export function pointedAt(finger: Point, count: number, middle: Point): number {
  const angle = Math.atan2(finger.x - middle.x, Math.max(1, middle.y + HAND_REACH - finger.y));
  return clamp(Math.round(angle / HAND_STEP + (count - 1) / 2), 0, count - 1);
}

/** Card `index` of `count` laid out in rows of `rows[r]`, each row in the middle of the stage. */
export function laidOut(index: number, rows: readonly number[], stage: LiquidStage, bottom: number): CardPlace {
  const gap = 12;
  const most = Math.max(...rows);
  const height = stage.height - stage.top - bottom;
  const scale = Math.min(
    (stage.width - gap * (most + 1)) / most / CARD.width,
    (height - gap * (rows.length + 1)) / rows.length / CARD.height,
    0.6,
  );
  let row = 0;
  let column = index;
  while (row < rows.length - 1 && column >= rows[row]) {
    column -= rows[row];
    row++;
  }
  return {
    x: stage.width / 2 + (column - (rows[row] - 1) / 2) * (CARD.width * scale + gap),
    y: stage.top + height / 2 + (row - (rows.length - 1) / 2) * (CARD.height * scale + gap),
    scale,
    rotation: 0,
  };
}

export interface TornStrip {
  /** How far round its own middle it has turned, in radians, and how far that has moved. */
  rotation: number;
  dx: number;
  dy: number;
}

/** The part of a strip that has come off, `width` long: it bends up around the place it is torn at, on its right. */
export function tornStrip(width: number, whole: number): TornStrip {
  const rotation = 0.34 * clamp(width / whole, 0, 1);
  return {
    rotation,
    dx: (width / 2) * (1 - Math.cos(rotation)),
    dy: -(width / 2) * Math.sin(rotation),
  };
}
