import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassDisclosurePhase, transitionDisclosureOnToggle } from './GlassDisclosurePhase';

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
