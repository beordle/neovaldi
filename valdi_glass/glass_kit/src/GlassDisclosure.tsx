import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';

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

export const DEFAULT_DISCLOSURE_SPRING: SpringAnimationOptions = {
  stiffness: 340,
  damping: 34,
  beginFromCurrentState: true,
};

export interface GlassDisclosureViewModel {
  readonly open: boolean;
  /** Changing `resetKey` snaps immediately to `open`/`closed` without animating (e.g. recycled list row). */
  readonly resetKey?: string;
  /** Spring parameters for height/opacity/slide transitions. Defaults to `DEFAULT_DISCLOSURE_SPRING`. */
  readonly spring?: SpringAnimationOptions;
  /** Subtle vertical travel (points) applied to the content plane while collapsed. Defaults to `-6`. */
  readonly slideOffset?: number;
  /** Optional observer notified whenever the FSM phase changes. */
  readonly onPhaseChange?: (phase: GlassDisclosurePhase) => void;
  readonly children?: unknown;
}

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

interface GlassDisclosureState {
  readonly phase: GlassDisclosurePhase;
}

/**
 * Single-Source-of-Truth (SSOT) spring disclosure container.
 *
 * Decouples the clipping aperture (`height: 0 <-> H`) from the content plane
 * (`position="absolute"` while transitioning, `position="relative"` once settled
 * open) so the very first expand measures natural height on frame 1 with zero
 * `setTimeout` heuristics and zero mid-spring child relayout.
 */
export class GlassDisclosure extends StatefulComponent<GlassDisclosureViewModel, GlassDisclosureState> {
  state: GlassDisclosureState = {
    phase: { _tag: 'closed' },
  };
  private lastMeasuredHeight = 0;
  private epoch = 0;

  private setPhase(phase: GlassDisclosurePhase): void {
    this.setState({ phase });
    this.viewModel.onPhaseChange?.(phase);
  }

  private runSpring(targetOpen: boolean, height: number, epoch: number): void {
    if (this.isDestroyed() || epoch !== this.epoch) return;
    const spring = this.viewModel.spring ?? DEFAULT_DISCLOSURE_SPRING;
    this.animate(
      {
        ...spring,
        beginFromCurrentState: spring.beginFromCurrentState ?? true,
        completion: (wasCanceled: boolean) => {
          if (wasCanceled || this.isDestroyed() || epoch !== this.epoch) return;
          this.setPhase(targetOpen ? { _tag: 'open' } : { _tag: 'closed' });
        },
      },
      () => {
        if (this.isDestroyed() || epoch !== this.epoch) return;
        this.setPhase({ _tag: 'animating', targetOpen, height });
      },
    );
  }

  onCreate(): void {
    const open = Boolean(this.viewModel.open);
    this.state = { phase: open ? { _tag: 'open' } : { _tag: 'closed' } };
  }

  onViewModelUpdate(prev?: GlassDisclosureViewModel): void {
    if (!prev) return;
    if (prev.resetKey !== this.viewModel.resetKey) {
      this.epoch += 1;
      this.lastMeasuredHeight = 0;
      const open = Boolean(this.viewModel.open);
      this.setPhase(open ? { _tag: 'open' } : { _tag: 'closed' });
      return;
    }
    if (prev.open === this.viewModel.open) return;

    const epoch = ++this.epoch;
    const step = transitionDisclosureOnToggle(this.state.phase, Boolean(this.viewModel.open), this.lastMeasuredHeight);
    if (step.nextPhase) {
      this.setPhase(step.nextPhase);
    }
    if (step.springAfterLayout) {
      const { open, height } = step.springAfterLayout;
      this.renderer.onLayoutComplete(() => this.runSpring(open, height, epoch));
    }
  }

  onDestroy(): void {
    this.epoch += 1;
  }

  private onContentLayout = (frame: ElementFrame): void => {
    const h = Math.ceil(frame.height);
    if (h > 0) {
      this.lastMeasuredHeight = h;
    }
    if (this.state.phase._tag === 'measuring' && this.viewModel.open) {
      const epoch = this.epoch;
      if (h > 0) {
        this.runSpring(true, h, epoch);
      } else {
        this.setPhase({ _tag: 'open' });
      }
    }
  };

  onRender(): void {
    const { phase } = this.state;
    if (phase._tag === 'closed') return;

    const settledOpen = phase._tag === 'open';
    const targetHeight = settledOpen
      ? undefined
      : phase._tag === 'anchoring'
        ? phase.height
        : phase._tag === 'animating'
          ? phase.targetOpen
            ? phase.height
            : 0
          : 0;
    const visuallyOpen =
      settledOpen || phase._tag === 'anchoring' || (phase._tag === 'animating' && phase.targetOpen);
    const slideOffset = this.viewModel.slideOffset ?? -6;

    <view
      width="100%"
      position="relative"
      height={targetHeight}
      opacity={visuallyOpen ? 1 : 0}
      slowClipping={!settledOpen}
    >
      <view
        position={settledOpen ? 'relative' : 'absolute'}
        top={settledOpen ? undefined : 0}
        left={settledOpen ? undefined : 0}
        right={settledOpen ? undefined : 0}
        width={settledOpen ? '100%' : undefined}
        translationY={visuallyOpen ? 0 : slideOffset}
        onLayout={this.onContentLayout}
      >
        <slot />
      </view>
    </view>;
  }
}
