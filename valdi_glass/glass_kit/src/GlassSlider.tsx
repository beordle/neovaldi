import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { clamp } from './GlassGeometry';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const TRACK_HEIGHT = 28;
/** The fill never gets narrower than a circle-ish cap, so it stays visible at 0. */
const MIN_FILL_WIDTH = 14;
/** How far the fill may stretch past either end while over-dragged, in points. */
const MAX_OVERSHOOT = 10;
const SETTLE_SPRING = { stiffness: 380, damping: 28, beginFromCurrentState: true };
const TAP_SPRING = { stiffness: 420, damping: 30, beginFromCurrentState: true };

export interface GlassSliderViewModel {
  /** Current value, from 0 to 1. */
  value: number;
  /** Called continuously while the value changes. */
  onChange: (value: number) => void;
  /** Called once when a drag or tap settles. */
  onChangeEnd?: (value: number) => void;
  theme: GlassTheme;
  accessibilityLabel?: string;
}

interface GlassSliderState {
  /** Measured track width; 0 until the first layout pass. */
  trackWidth: number;
  /** Rubber-band stretch past either end while over-dragged, in points. */
  overshoot: number;
}

/**
 * A capsule slider whose fill follows the finger one to one and rubber-bands past either end.
 *
 * Fills the width of its parent.
 */
export class GlassSlider extends StatefulComponent<GlassSliderViewModel, GlassSliderState> {
  state: GlassSliderState = { trackWidth: 0, overshoot: 0 };

  onRender(): void {
    const { value, theme, accessibilityLabel } = this.viewModel;
    const { trackWidth, overshoot } = this.state;
    const fillWidth = clamp(trackWidth * value + overshoot, MIN_FILL_WIDTH, trackWidth + MAX_OVERSHOOT);

    <view
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={theme.trackFill}
      touchAreaExtensionTop={10}
      touchAreaExtensionBottom={10}
      touchAreaExtensionLeft={6}
      touchAreaExtensionRight={6}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(value * 100)}%`}
      onLayout={this.onLayout}
      onTap={this.onTap}
      onDrag={this.onDrag}
    >
      {trackWidth > 0 ? (
        <OpticalView width={fillWidth} height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor="#FFFFFF" />
      ) : undefined}
    </view>;
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.trackWidth) {
      this.setState({ trackWidth: frame.width });
    }
  };

  private onTap = (event: TouchEvent): void => {
    const { trackWidth } = this.state;
    if (trackWidth <= 0) {
      return;
    }
    const value = clamp(event.x / trackWidth, 0, 1);
    this.animate(TAP_SPRING, () => {
      this.setState({ overshoot: 0 });
      this.viewModel.onChange(value);
    });
    this.viewModel.onChangeEnd?.(value);
  };

  private onDrag = (event: DragEvent): void => {
    const { trackWidth } = this.state;
    if (trackWidth <= 0) {
      return;
    }
    const raw = event.x / trackWidth;
    const value = clamp(raw, 0, 1);

    if (event.state === TouchEventState.Ended) {
      this.animate(SETTLE_SPRING, () => {
        this.setState({ overshoot: 0 });
      });
      this.viewModel.onChangeEnd?.(value);
      return;
    }
    // Not animated: the fill tracks the finger one to one.
    this.setState({ overshoot: clamp((raw - value) * MAX_OVERSHOOT, -MAX_OVERSHOOT, MAX_OVERSHOOT) });
    this.viewModel.onChange(value);
  };
}
