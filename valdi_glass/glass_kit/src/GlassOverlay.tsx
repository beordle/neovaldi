import { Component } from 'valdi_core/src/Component';
import { GlassMotion } from './GlassMotion';

/** How far the content travels while it arrives or leaves, in points. */
const TRAVEL = 36;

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

/**
 * A full-size layer presenting its children above the rest of the screen. While closed the
 * content is transparent, which the renderer skips entirely, and takes no touches. While open,
 * touches outside the content do not reach what is underneath.
 *
 * The overlay follows `open`; change it inside `animate(GlassMotion.open | dismiss, ...)` to
 * have the content fade and slide. Place it as the last child of the element it should cover.
 */
export class GlassOverlay extends Component<GlassOverlayViewModel> {
  onRender(): void {
    const { open, scrimColor } = this.viewModel;
    const placement = this.viewModel.placement ?? 'center';
    const edgeInset = this.viewModel.edgeInset ?? 0;

    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={open}>
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        backgroundColor={scrimColor}
        opacity={open ? 1 : 0}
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
        opacity={open ? 1 : 0}
        translationY={open ? 0 : placement === 'top' ? -TRAVEL : TRAVEL}
      >
        <slot />
      </view>
    </view>;
  }

  private onTapOutside = (): void => {
    this.animate(GlassMotion.dismiss, () => {
      this.viewModel.onDismiss?.();
    });
  };
}
