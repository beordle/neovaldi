/**
 * Algebraic 5-state lifecycle for a spring-driven disclosure container.
 *
 * - `closed`: unmounted (zero layout/render cost).
 * - `measuring`: aperture mounted at `height=0`, content plane detached via
 *   `position="absolute"` so Yoga delivers exact unconstrained height `H` on
 *   the very first `onLayout` without any timer heuristic.
 * - `anchoring`: explicit numeric `height=H` committed for one layout pass
 *   before springing `H -> 0` on close.
 * - `animating`: spring in flight (`0 -> H` when `targetOpen`, `H -> 0` when closing).
 * - `open`: settled open; aperture releases `height` to `undefined` and content
 *   plane returns to normal flow so nested disclosures can grow freely.
 */
export type GlassDisclosurePhase =
  | { readonly _tag: 'closed' }
  | { readonly _tag: 'measuring' }
  | { readonly _tag: 'anchoring'; readonly height: number }
  | { readonly _tag: 'animating'; readonly targetOpen: boolean; readonly height: number }
  | { readonly _tag: 'open' };

export interface GlassDisclosureTransition {
  readonly nextPhase?: GlassDisclosurePhase;
  /** When set, schedule `runSpring(springTarget.open, springTarget.height)` after `onLayoutComplete`. */
  readonly springAfterLayout?: { readonly open: boolean; readonly height: number };
}

/** Pure transition function for `open` prop toggles; shared by runtime and unit tests. */
export function transitionDisclosureOnToggle(
  current: GlassDisclosurePhase,
  wantOpen: boolean,
  lastMeasuredHeight: number,
): GlassDisclosureTransition {
  if (wantOpen) {
    if (current._tag === 'open' || (current._tag === 'animating' && current.targetOpen)) {
      return {};
    }
    if (current._tag === 'animating' || current._tag === 'anchoring') {
      const h = lastMeasuredHeight > 0 ? lastMeasuredHeight : current.height;
      return { springAfterLayout: { open: true, height: h } };
    }
    return { nextPhase: { _tag: 'measuring' } };
  }

  // Closing
  if (current._tag === 'closed' || current._tag === 'measuring') {
    return current._tag === 'closed' ? {} : { nextPhase: { _tag: 'closed' } };
  }
  if (current._tag === 'animating' && !current.targetOpen) {
    return {};
  }
  const h =
    lastMeasuredHeight > 0
      ? lastMeasuredHeight
      : current._tag === 'animating' || current._tag === 'anchoring'
        ? current.height
        : 0;
  if (h <= 0) {
    return { nextPhase: { _tag: 'closed' } };
  }
  if (current._tag === 'open') {
    return {
      nextPhase: { _tag: 'anchoring', height: h },
      springAfterLayout: { open: false, height: h },
    };
  }
  return { springAfterLayout: { open: false, height: h } };
}
