import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';

/**
 * The springs every glass control moves with. A change is animated by making it inside
 * `component.animate(GlassMotion.<token>, () => { ... })`; a change made outside one is instant,
 * which is what following a finger wants.
 */
function spring(stiffness: number, damping: number): SpringAnimationOptions {
  return { stiffness, damping, beginFromCurrentState: true };
}

export const GlassMotion = {
  /** A surface reacting to a finger landing on it. */
  press: spring(440, 26),
  /** A pressed surface relaxing after the finger lifts. */
  release: spring(360, 24),
  /** A selection indicator moving to another item, or a switch flipping. */
  select: spring(420, 30),
  /** A sheet, menu or banner arriving. */
  open: spring(380, 28),
  /** A sheet, menu or banner leaving; firmer, so it does not bounce on the way out. */
  dismiss: spring(360, 32),
  /** A dragged element coming to rest after release. */
  settle: spring(380, 26),
  /** A playful snap with visible overshoot, for liquid merges and pulses. */
  bouncy: spring(340, 18),
};
