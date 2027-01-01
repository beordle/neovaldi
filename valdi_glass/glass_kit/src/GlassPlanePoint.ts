import { clamp } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';

/** Where a finger or a key is on a plane: 0 to 1 from its left and from its top. */
export interface GlassPlanePoint {
  x: number;
  y: number;
}

/** Where an arrow takes a mark that is at `point`, or undefined for a key that is not the plane's. */
export function planePointAfter(press: GlassKeyPress, point: GlassPlanePoint, step: GlassPlanePoint): GlassPlanePoint | undefined {
  if (press.modified) {
    return undefined;
  }
  const moved = (dx: number, dy: number): GlassPlanePoint => ({
    x: clamp(point.x + dx * step.x, 0, 1),
    y: clamp(point.y + dy * step.y, 0, 1),
  });
  switch (press.key) {
    case 'ArrowLeft':
      return moved(-1, 0);
    case 'ArrowRight':
      return moved(1, 0);
    case 'ArrowUp':
      return moved(0, -1);
    case 'ArrowDown':
      return moved(0, 1);
    default:
      return undefined;
  }
}
