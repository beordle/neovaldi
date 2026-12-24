import { clamp } from './GlassGeometry';

/** How a row looks `distance` rows from the band: it fades and shrinks as it turns away, and is gone past the next one. */
export function wheelRowLook(distance: number): { opacity: number; scale: number } {
  const away = Math.abs(distance);
  const opacity = away <= 1 ? 1 - 0.4 * away : Math.max(0, 0.6 * (1 - (away - 1) / 0.6));
  return { opacity, scale: 1 - 0.1 * Math.min(away, 2) };
}

/** The row a wheel let go at `position`, rolling on by `flick` rows, comes to rest on. */
export function wheelRest(position: number, flick: number, count: number): number {
  return clamp(Math.round(position + flick), 0, Math.max(0, count - 1));
}
