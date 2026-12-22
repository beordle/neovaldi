import { StatefulComponent } from 'valdi_core/src/Component';
import { GlassMotion } from './GlassMotion';

/** How far the content travels while it arrives or leaves, in points. */
const TRAVEL = 28;

export type GlassOverlayPlacement = 'center' | 'bottom' | 'top' | 'free';

export interface GlassOverlayViewModel {
  open: boolean;
  /** Called when the area outside the content is tapped. */
  onDismiss?: () => void;
  /**
   * Where the content sits. `center`, `bottom` and `top` align it within the overlay; `free`
   * leaves positioning to the content itself, for surfaces anchored to another element.
   * Defaults to `center`.
   */
  placement?: GlassOverlayPlacement;
  /** Color dimming everything behind the content. Leave out for no dimming. */
  scrimColor?: string;
  /** Space kept free between the content and the edge it is placed against. */
  edgeInset?: number;
  children?: unknown;
}

interface GlassOverlayState {
  /** Whether the content is in the tree. It stays mounted until it has finished leaving. */
  mounted: boolean;
  /** Whether the content is, or is moving towards being, fully visible. */
  shown: boolean;
}

/**
 * A full-size layer presenting its children above the rest of the screen. The content fades and
 * slides in when `open` turns true and out when it turns false, and is unmounted while closed.
 * Touches outside the content do not reach what is underneath.
 *
 * Place it as the last child of the element it should cover.
 */
export class GlassOverlay extends StatefulComponent<GlassOverlayViewModel, GlassOverlayState> {
  state: GlassOverlayState = { mounted: false, shown: false };

  onCreate(): void {
    if (this.viewModel.open) {
      this.setState({ mounted: true, shown: true });
    }
  }

  onViewModelUpdate(previous?: GlassOverlayViewModel): void {
    if (previous === undefined || previous.open === this.viewModel.open) {
      return;
    }
    if (this.viewModel.open) {
      // Mount in the resting-closed pose first, so the animation has a pose to start from.
      this.setState({ mounted: true, shown: false });
    }
    // The parent is rendering right now; start the transition once that render is done.
    this.setTimeoutDisposable(this.runTransition, 0);
  }

  onRender(): void {
    if (!this.state.mounted) {
      return;
    }
    const { scrimColor } = this.viewModel;
    const { shown } = this.state;
    const placement = this.viewModel.placement ?? 'center';
    const edgeInset = this.viewModel.edgeInset ?? 0;

    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={shown}>
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        backgroundColor={scrimColor}
        opacity={shown ? 1 : 0}
        onTap={this.onTapOutside}
      />
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        justifyContent={placement === 'bottom' ? 'flex-end' : placement === 'top' ? 'flex-start' : 'center'}
        alignItems={placement === 'free' ? 'stretch' : 'center'}
        paddingBottom={placement === 'bottom' ? edgeInset : 0}
        paddingTop={placement === 'top' ? edgeInset : 0}
        opacity={shown ? 1 : 0}
        translationY={shown ? 0 : placement === 'top' ? -TRAVEL : TRAVEL}
      >
        <slot />
      </view>
    </view>;
  }

  private runTransition = (): void => {
    const { open } = this.viewModel;
    if (open === this.state.shown) {
      return;
    }
    if (open) {
      this.animate(GlassMotion.open, () => {
        this.setState({ shown: true });
      });
      return;
    }
    void this.animatePromise(GlassMotion.dismiss, () => {
      this.setState({ shown: false });
    }).then(() => {
      // Reopened while leaving: the content must stay.
      if (!this.isDestroyed() && !this.viewModel.open) {
        this.setState({ mounted: false });
      }
    });
  };

  private onTapOutside = (): void => {
    this.viewModel.onDismiss?.();
  };
}
