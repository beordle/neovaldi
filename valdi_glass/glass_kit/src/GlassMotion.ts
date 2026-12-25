import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { followHostReducedMotion } from './GlassReducedMotion';

/**
 * The springs every glass control moves with. A change is animated by making it inside
 * `component.animate(GlassMotion.<token>, () => { ... })`; a change made outside one is instant,
 * which is what following a finger wants. Where the person asked for less motion, each comes to
 * rest without passing its mark.
 */
function spring(stiffness: number, damping: number): SpringAnimationOptions {
  // The least damping, at the mass of 1 these springs have, that does not overshoot.
  const critical = 2 * Math.sqrt(stiffness);
  return {
    stiffness,
    // Read as each animation starts, so a token kept in a constant follows the setting too.
    get damping(): number {
      return followHostReducedMotion().current ? Math.max(damping, critical) : damping;
    },
    beginFromCurrentState: true,
  };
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
  /** A button's glass growing into its menu. */
  grow: spring(340, 29),
  /** The menu's glass shrinking back: quicker, and a little past the button before it is one again. */
  shrink: spring(640, 38),
  /** A dragged element coming to rest after release. */
  settle: spring(380, 26),
  /** A playful snap with visible overshoot, for liquid merges and pulses. */
  bouncy: spring(340, 18),
};
