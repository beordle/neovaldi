import { rubberBandClamp } from './GlassGeometry';

/** The side of a row its actions are on: the one a line of text begins at, or the one it ends at. */
export type GlassSwipeSide = 'leading' | 'trailing';

/** How far a row travels to show its actions: to the right for the leading ones, to the left for the trailing ones. */
export interface GlassSwipeReach {
  leading: number;
  trailing: number;
  /** The width of the row; 0 until it is laid out. */
  width: number;
  /** The sides on which a swipe across the row runs the outermost action. */
  fullLeading: boolean;
  fullTrailing: boolean;
}

/** How much of the row a swipe crosses to run the outermost action. */
const FULL_SWIPE_PORTION = 0.6;
/** Past this much of the way to its actions, the row opens. */
const OPEN_PORTION = 0.4;

/** Where the row goes under a finger that asks for `offset`: with it as far as it has something to show, and stretching past that. */
export function swipeFollow(offset: number, reach: GlassSwipeReach): number {
  const min = reach.fullTrailing ? -Math.max(reach.trailing, reach.width) : -reach.trailing;
  const max = reach.fullLeading ? Math.max(reach.leading, reach.width) : reach.leading;
  return rubberBandClamp(offset, min, max);
}

/** The side whose outermost action runs if the row is let go at `offset`. */
export function swipeCommit(offset: number, reach: GlassSwipeReach): GlassSwipeSide | undefined {
  const side: GlassSwipeSide = offset < 0 ? 'trailing' : 'leading';
  const full = side === 'trailing' ? reach.fullTrailing : reach.fullLeading;
  // On a narrow row the actions may themselves reach that far: showing them is not running one.
  const least = Math.max(reach.width * FULL_SWIPE_PORTION, reach[side] * (1 + OPEN_PORTION));
  return full && reach.width > 0 && reach[side] > 0 && Math.abs(offset) >= least ? side : undefined;
}

/** The side a row let go at `offset`, on its way `flick` points further, comes to rest showing. */
export function swipeRest(offset: number, flick: number, reach: GlassSwipeReach): GlassSwipeSide | undefined {
  const aimed = offset + flick;
  // A flick back closes the row; it does not carry it through to the other side.
  if (offset < 0 && reach.trailing > 0 && aimed < -reach.trailing * OPEN_PORTION) {
    return 'trailing';
  }
  if (offset > 0 && reach.leading > 0 && aimed > reach.leading * OPEN_PORTION) {
    return 'leading';
  }
  return undefined;
}

/** Where a row rests that shows `side`. */
export function swipeOffsetOf(side: GlassSwipeSide | undefined, reach: GlassSwipeReach): number {
  return side === undefined ? 0 : side === 'leading' ? reach.leading : -reach.trailing;
}

/** How the actions of a side are drawn in the room the row leaves them. */
export interface GlassSwipeActionsFrame {
  /** The width they are laid out in: their own, or more where the row was pulled past it. */
  width: number;
  /** Their size, from the edge they are at: whole once there is room for all of them. */
  scale: number;
}

/**
 * The frame of actions `reach` wide in `room`. They grow out of their edge together with the room,
 * in their own shape, and are never over the content.
 */
export function swipeActionsFrame(room: number, reach: number): GlassSwipeActionsFrame {
  return { width: Math.max(room, reach), scale: reach > 0 ? Math.min(1, Math.max(0, room) / reach) : 0 };
}
