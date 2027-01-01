import { clamp } from './GlassGeometry';

/** How far the content is pulled down for letting go to refresh it, in points. */
export const REFRESH_PULL = 64;

/** How far a scroll at `offset` is pulled past its top. */
export function pullOf(offset: number): number {
  return Math.max(0, -offset);
}

/** How much of the way to a refresh a pull is, from 0 to 1. */
export function refreshProgress(pull: number): number {
  return clamp(pull / REFRESH_PULL, 0, 1);
}

/** Whether letting go of a scroll at `offset` starts a refresh. One under way is not started again. */
export function startsRefresh(offset: number, refreshing: boolean): boolean {
  return !refreshing && pullOf(offset) >= REFRESH_PULL;
}
