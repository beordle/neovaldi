import { GLASS_METRICS } from './GlassMetrics';

export function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

/** Fraction of the finger's travel a rubber band follows at the moment it starts to stretch. */
const RUBBER_BAND_STIFFNESS = 0.55;

/**
 * How far an element stretches when pulled `distance` points past the end of its travel. The
 * stretch follows the finger closely at first and flattens out toward `limit`, which it never
 * reaches. The sign of `distance` is kept.
 */
export function rubberBand(distance: number, limit: number): number {
  if (limit <= 0) {
    return 0;
  }
  const pull = Math.abs(distance);
  const stretch = (1 - 1 / ((pull * RUBBER_BAND_STIFFNESS) / limit + 1)) * limit;
  return distance < 0 ? -stretch : stretch;
}

/** How far a dragged element stretches past the end of its travel unless it says otherwise: 10 units. */
export const RUBBER_BAND_LIMIT = GLASS_METRICS.space(10);

/**
 * `position` as a dragged element shows it: followed exactly between `min` and `max`, and
 * stretching up to `limit` points past either end like a rubber band.
 */
export function rubberBandClamp(position: number, min: number, max: number, limit = RUBBER_BAND_LIMIT): number {
  if (position < min) {
    return min + rubberBand(position - min, limit);
  }
  return position > max ? max + rubberBand(position - max, limit) : position;
}

/**
 * The horizontal run a thumb, fill or pill travels along, as measured by `onLayout`. Converts
 * between a position in points inside the element and a value from 0 to 1.
 */
export class Track {
  /**
   * @param length Width of the element; 0 until the first layout pass.
   * @param inset Space at each end the travel does not cover.
   */
  constructor(readonly length: number = 0, readonly inset: number = 0) {}

  /** Length of the travel itself, without the insets. */
  get span(): number {
    return Math.max(0, this.length - this.inset * 2);
  }

  /** Whether a layout pass has measured the track, so positions can be converted. */
  get measured(): boolean {
    return this.span > 0;
  }

  /** The value under `position`, clamped to the track and rounded to a multiple of `step` if given. */
  valueAt(position: number, step?: number): number {
    const span = this.span;
    if (span <= 0) {
      return 0;
    }
    const value = clamp((position - this.inset) / span, 0, 1);
    return step !== undefined && step > 0 ? clamp(Math.round(value / step) * step, 0, 1) : value;
  }

  /** The position of `value` inside the element, in points. */
  positionOf(value: number): number {
    return this.inset + clamp(value, 0, 1) * this.span;
  }
}

/**
 * The measures every thin-track slider shares, so that two of them side by side are the same
 * control: the height of the row, of the track, and of a thumb at rest.
 */
export const SLIDER_HEIGHT = GLASS_METRICS.height.control;
export const SLIDER_TRACK_HEIGHT = GLASS_METRICS.bar.rail;
export const SLIDER_THUMB_REST = { width: 34, height: 28 };
