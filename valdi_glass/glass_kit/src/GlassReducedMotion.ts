import { observeReducedMotion } from 'glass_kit/src/GlassHostBridge';
import { GlassStore } from './GlassStore';

/**
 * Whether the person has asked the system for less motion. The app's own is `glassReducedMotion`,
 * which the host keeps current. While it is set, the springs of `GlassMotion` do not overshoot, and
 * what arrives from beyond an edge fades in where it stays instead of travelling there. What
 * follows a finger still does: that motion is the person's own.
 */
export class GlassReducedMotionStore extends GlassStore<boolean> {
  constructor() {
    super(false);
  }

  /** Sets the preference, keeping quiet when it is the one already set. */
  report(reduced: boolean): void {
    if (reduced !== this.current) {
      this.set(reduced);
    }
  }
}

/** The preference of the person using this app: one, since there is one system setting. */
export const glassReducedMotion = new GlassReducedMotionStore();

let followingHost = false;

/** Has the host report its setting to `glassReducedMotion`, and returns it. Harmless when repeated. */
export function followHostReducedMotion(): GlassReducedMotionStore {
  if (!followingHost) {
    followingHost = true;
    observeReducedMotion?.(reduced => {
      glassReducedMotion.report(reduced);
    });
  }
  return glassReducedMotion;
}
