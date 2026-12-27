import { clamp } from './GlassGeometry';

/** Names one of the things of a `GlassPickUp`. */
export type GlassPickUpId = string | number;

/** How a thing is turned out of the screen, in degrees, as `tiltX` and `tiltY` take them. */
export interface GlassTurn {
  tiltX: number;
  tiltY: number;
}

/** Where one thing of a `GlassPickUp` is between its place and up close. */
export interface GlassHeld {
  /** It is up close, or on its way there: draw it there. Otherwise draw it in its place. */
  up: boolean;
  /** It is over the veil: up, or on its way either way. */
  raised: boolean;
  /** What to give the thing as its own `zIndex`. Undefined while it lies in its place. */
  zIndex?: number;
  /** How a finger has turned it. Undefined while none does: the thing is held as it likes. */
  turn?: GlassTurn;
}

export interface GlassPickUpOrder {
  up?: GlassPickUpId;
  /** What is over the veil, the last picked up last. */
  raised: readonly GlassPickUpId[];
}

/** The `zIndex` of the veil. What lies in its place stays under it. */
export const GLASS_PICK_UP_VEIL = 1000;

/** `id` is over the veil, above all others that are, and has not set off yet. */
export function raisedTo(order: GlassPickUpOrder, id: GlassPickUpId): GlassPickUpOrder {
  return { ...order, raised: [...order.raised.filter(other => other !== id), id] };
}

/** Everything has come to rest: only what is up stays over the veil. */
export function settled(order: GlassPickUpOrder): GlassPickUpOrder {
  return { ...order, raised: order.raised.filter(id => id === order.up) };
}

export function heldIn(order: GlassPickUpOrder, id: GlassPickUpId, turn?: GlassTurn): GlassHeld {
  const above = order.raised.indexOf(id);
  const up = order.up === id;
  return { up, raised: above >= 0, zIndex: above >= 0 ? GLASS_PICK_UP_VEIL + 1 + above : undefined, turn: up ? turn : undefined };
}

/** Degrees a thing turns for each point the finger goes. */
const TURN = 0.22;

/** How a thing is turned by a finger that has gone `deltaX`, `deltaY`: the side the finger goes to goes away. */
export const turnedBy = (deltaX: number, deltaY: number, most: number): GlassTurn => ({
  tiltX: clamp(-deltaY * TURN, -most, most),
  tiltY: clamp(deltaX * TURN, -most, most),
});
