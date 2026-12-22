import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { clamp } from './GlassGeometry';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const HEIGHT = 34;
const TRACK_HEIGHT = 8;
const THUMB_REST = { width: 28, height: 28 };
const THUMB_HELD = { width: 34, height: 32 };

type Thumb = 'lower' | 'upper';

export interface GlassRangeSliderViewModel {
  /** Lower bound of the selected range, from 0 to 1. */
  lower: number;
  /** Upper bound of the selected range, from 0 to 1. */
  upper: number;
  onChange: (lower: number, upper: number) => void;
  theme: GlassTheme;
  /** Smallest allowed distance between the bounds. Defaults to 0.12. */
  minimumSpan?: number;
  accessibilityLabel?: string;
}

interface GlassRangeSliderState {
  /** Measured track width; 0 until the first layout pass. */
  trackWidth: number;
  /** The thumb being dragged, if any. */
  heldThumb?: Thumb;
}

/**
 * A slider with two glass thumbs selecting a range. A touch grabs the nearest thumb.
 *
 * Fills the width of its parent.
 */
export class GlassRangeSlider extends StatefulComponent<GlassRangeSliderViewModel, GlassRangeSliderState> {
  state: GlassRangeSliderState = { trackWidth: 0 };

  onRender(): void {
    const { lower, upper, theme, accessibilityLabel } = this.viewModel;
    const { trackWidth } = this.state;

    <view
      height={HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={10}
      touchAreaExtensionBottom={10}
      touchAreaExtensionLeft={12}
      touchAreaExtensionRight={12}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(lower * 100)}% – ${Math.round(upper * 100)}%`}
      onLayout={this.onLayout}
      onTouchStart={this.onTouchStart}
      onDrag={this.onDrag}
      onTouchEnd={this.onTouchEnd}
    >
      <view height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.22)'} />
      {trackWidth > 0 ? (
        <OpticalView
          position="absolute"
          left={trackWidth * lower}
          top={(HEIGHT - TRACK_HEIGHT) / 2}
          width={Math.max(12, trackWidth * (upper - lower))}
          height={TRACK_HEIGHT}
          borderRadius={TRACK_HEIGHT / 2}
          backgroundColor={theme.accent}
          backgroundColorEnd="#30D158"
          gradAngle={0}
        />
      ) : undefined}
      {trackWidth > 0 ? this.renderThumb('lower', lower) : undefined}
      {trackWidth > 0 ? this.renderThumb('upper', upper) : undefined}
    </view>;
  }

  private renderThumb(thumb: Thumb, value: number): void {
    const held = this.state.heldThumb === thumb;
    const size = held ? THUMB_HELD : THUMB_REST;
    <LiquidGlass
      key={thumb}
      position="absolute"
      left={0}
      top={(HEIGHT - size.height) / 2}
      // Moved by translation so following the finger never triggers a layout pass.
      translationX={clamp(this.state.trackWidth * value - size.width / 2, 0, this.state.trackWidth - size.width)}
      width={size.width}
      height={size.height}
      borderRadius={16}
      glassBlurRadius={held ? 0.1 : 0.45}
      glassTint={held ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.88)'}
      bevelWidth={10}
      refractStrength={held ? 24 : 10}
    />;
  }

  private move(x: number): void {
    const { trackWidth } = this.state;
    if (trackWidth <= 0) {
      return;
    }
    const { lower, upper } = this.viewModel;
    const span = this.viewModel.minimumSpan ?? 0.12;
    const value = clamp(x / trackWidth, 0, 1);
    const thumb = this.state.heldThumb ?? (Math.abs(value - lower) <= Math.abs(value - upper) ? 'lower' : 'upper');
    if (thumb !== this.state.heldThumb) {
      this.animate(GlassMotion.press, () => {
        this.setState({ heldThumb: thumb });
      });
    }
    if (thumb === 'lower') {
      this.viewModel.onChange(Math.min(upper - span, value), upper);
    } else {
      this.viewModel.onChange(lower, Math.max(lower + span, value));
    }
  }

  private release(): void {
    if (this.state.heldThumb !== undefined) {
      this.animate(GlassMotion.release, () => {
        this.setState({ heldThumb: undefined });
      });
    }
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.trackWidth) {
      this.setState({ trackWidth: frame.width });
    }
  };

  private onTouchStart = (event: TouchEvent): void => {
    this.move(event.x);
  };

  private onDrag = (event: DragEvent): void => {
    if (event.state === TouchEventState.Ended) {
      this.release();
      return;
    }
    this.move(event.x);
  };

  private onTouchEnd = (): void => {
    this.release();
  };
}
