import { clamp, steppedValue } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';

/**
 * What a key asks of a control that holds a value: so many steps up (positive) or down, or one
 * of its two ends.
 */
export type GlassValueMove = number | 'least' | 'most';

/** The part of the track one arrow press moves a slider that has no step of its own. */
export const SLIDER_KEY_STEP = 0.05;

/**
 * What `press` asks of a control that holds a value, as the platforms have it: the up arrow and
 * the arrow that points the way the layout runs (right, or left in a right-to-left layout) are
 * one step up, the other two one step down, Home is the least value and End the most. A press
 * with Control, Alt or the command key held is a shortcut and asks nothing, as does any other key.
 */
export function valueMoveOf(press: GlassKeyPress): GlassValueMove | undefined {
  if (press.modified) {
    return undefined;
  }
  const forward = press.rightToLeft === true ? 'ArrowLeft' : 'ArrowRight';
  switch (press.key) {
    case 'ArrowUp':
      return 1;
    case 'ArrowDown':
      return -1;
    case 'ArrowLeft':
    case 'ArrowRight':
      return press.key === forward ? 1 : -1;
    case 'Home':
      return 'least';
    case 'End':
      return 'most';
    default:
      return undefined;
  }
}

/**
 * `value`, between `min` and `max`, after `move`: stepped by `step` on the grid counted from
 * `min`, or at the end the move names.
 */
export function movedValue(value: number, move: GlassValueMove, min: number, max: number, step: number): number {
  if (move === 'least') {
    return min;
  }
  if (move === 'most') {
    return max;
  }
  return steppedValue(value, move, min, max, step);
}

/**
 * The value of a slider that runs from 0 to 1 after `press`, or undefined when the press is not
 * one that moves it. `step` is the slider's own; one without moves by `SLIDER_KEY_STEP`.
 */
export function sliderValueAfter(press: GlassKeyPress, value: number, step?: number): number | undefined {
  const move = valueMoveOf(press);
  if (move === undefined) {
    return undefined;
  }
  return movedValue(clamp(value, 0, 1), move, 0, 1, step !== undefined && step > 0 ? step : SLIDER_KEY_STEP);
}

/**
 * The range of a two-thumb slider after `press` on one of its thumbs, or undefined when the
 * press is not one that moves it. A thumb stops `gap` short of the other: Home takes the upper
 * thumb down to the lower one, not to the start of the track.
 */
export function rangeAfter(
  press: GlassKeyPress,
  thumb: 'lower' | 'upper',
  lower: number,
  upper: number,
  gap: number,
  step?: number,
): { lower: number; upper: number } | undefined {
  const value = sliderValueAfter(press, thumb === 'lower' ? lower : upper, step);
  if (value === undefined) {
    return undefined;
  }
  return thumb === 'lower' ? { lower: Math.min(value, upper - gap), upper } : { lower, upper: Math.max(value, lower + gap) };
}

/** Whether a switch is on after `press`, or undefined when the press is not one that sets it: a step up is on, a step down off. */
export function toggleAfter(press: GlassKeyPress): boolean | undefined {
  const move = valueMoveOf(press);
  if (move === undefined) {
    return undefined;
  }
  return move === 'most' || (move !== 'least' && move > 0);
}
