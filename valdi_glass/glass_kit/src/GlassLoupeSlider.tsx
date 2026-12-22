import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { clamp } from './GlassGeometry';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const HEIGHT = 44;
const TRACK_HEIGHT = 8;
const TICK_WIDTH = 4;
/** A thumb released within this distance of a tick snaps onto it, as a fraction of the track. */
const TICK_SNAP_DISTANCE = 0.045;
const THUMB_REST = { width: 34, height: 28 };
const THUMB_LIFTED = { width: 52, height: 38 };
const LIFT_SPRING = { stiffness: 440, damping: 26, beginFromCurrentState: true };
const SETTLE_SPRING = { stiffness: 400, damping: 28, beginFromCurrentState: true };

export interface GlassLoupeSliderViewModel {
  /** Current value, from 0 to 1. */
  value: number;
  onChange: (value: number) => void;
  theme: GlassTheme;
  /** Number of evenly spaced tick marks, including both ends. Defaults to none. */
  tickCount?: number;
  accessibilityLabel?: string;
}

interface GlassLoupeSliderState {
  /** Measured track width; 0 until the first layout pass. */
  trackWidth: number;
  /** Whether the thumb is held; a held thumb swells into a clear magnifying droplet. */
  lifted: boolean;
}

/**
 * A thin-track slider whose thumb turns into a magnifying glass droplet while held.
 *
 * Fills the width of its parent.
 */
export class GlassLoupeSlider extends StatefulComponent<GlassLoupeSliderViewModel, GlassLoupeSliderState> {
  state: GlassLoupeSliderState = { trackWidth: 0, lifted: false };

  onRender(): void {
    const { value, theme, accessibilityLabel } = this.viewModel;
    const { trackWidth, lifted } = this.state;
    const thumb = lifted ? THUMB_LIFTED : THUMB_REST;

    <view
      height={HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={8}
      touchAreaExtensionBottom={8}
      touchAreaExtensionLeft={12}
      touchAreaExtensionRight={12}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(value * 100)}%`}
      onLayout={this.onLayout}
      onTouchStart={this.onTouchStart}
      onTap={this.onTap}
      onDrag={this.onDrag}
      onTouchEnd={this.onTouchEnd}
    >
      <view height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.22)'}>
        <OpticalView
          width={Math.max(TRACK_HEIGHT, trackWidth * value)}
          height={TRACK_HEIGHT}
          borderRadius={TRACK_HEIGHT / 2}
          backgroundColor="#0A84FF"
          backgroundColorEnd="#5AC8FA"
          gradAngle={0}
        />
      </view>
      {this.renderTicks()}
      {trackWidth > 0 ? (
        <LiquidGlass
          position="absolute"
          left={0}
          top={(HEIGHT - thumb.height) / 2}
          // Moved by translation so following the finger never triggers a layout pass.
          translationX={clamp(trackWidth * value - thumb.width / 2, 0, trackWidth - thumb.width)}
          width={thumb.width}
          height={thumb.height}
          borderRadius={thumb.height / 2}
          glassBlurRadius={lifted ? 0.06 : 0.45}
          glassTint={lifted ? 'rgba(255,255,255,0.12)' : 'rgba(255,255,255,0.82)'}
          bevelWidth={lifted ? 16 : 8}
          refractStrength={lifted ? 28 : 10}
          rimIntensity={lifted ? 1.55 : 1.0}
          edrSpecularGain={lifted ? 2.75 : 1.45}
        />
      ) : undefined}
    </view>;
  }

  private renderTicks(): void {
    const { trackWidth } = this.state;
    const tickCount = this.viewModel.tickCount ?? 0;
    if (trackWidth <= 0 || tickCount < 2) {
      return;
    }
    for (let tick = 0; tick < tickCount; tick++) {
      <view
        key={`tick-${tick}`}
        position="absolute"
        left={(tick * (trackWidth - TICK_WIDTH)) / (tickCount - 1)}
        top={(HEIGHT - TRACK_HEIGHT) / 2}
        width={TICK_WIDTH}
        height={TRACK_HEIGHT}
        borderRadius={TICK_WIDTH / 2}
        backgroundColor="rgba(255,255,255,0.55)"
      />;
    }
  }

  private valueAt(x: number): number {
    return this.state.trackWidth > 0 ? clamp(x / this.state.trackWidth, 0, 1) : this.viewModel.value;
  }

  private setLifted(lifted: boolean, spring: typeof LIFT_SPRING): void {
    if (this.state.lifted !== lifted) {
      this.animate(spring, () => {
        this.setState({ lifted });
      });
    }
  }

  /** Drops the thumb, pulling it onto a tick when it was released close to one. */
  private release(): void {
    if (!this.state.lifted) {
      return;
    }
    const { value } = this.viewModel;
    const steps = (this.viewModel.tickCount ?? 0) - 1;
    const nearest = steps > 0 ? Math.round(value * steps) / steps : value;
    this.animate(SETTLE_SPRING, () => {
      this.setState({ lifted: false });
      if (nearest !== value && Math.abs(nearest - value) < TICK_SNAP_DISTANCE) {
        this.viewModel.onChange(nearest);
      }
    });
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.trackWidth) {
      this.setState({ trackWidth: frame.width });
    }
  };

  private onTouchStart = (event: TouchEvent): void => {
    this.viewModel.onChange(this.valueAt(event.x));
    this.setLifted(true, LIFT_SPRING);
  };

  private onTap = (event: TouchEvent): void => {
    const value = this.valueAt(event.x);
    this.animate(SETTLE_SPRING, () => {
      this.setState({ lifted: false });
      this.viewModel.onChange(value);
    });
  };

  private onDrag = (event: DragEvent): void => {
    if (event.state === TouchEventState.Ended) {
      this.release();
      return;
    }
    this.setLifted(true, LIFT_SPRING);
    // Not animated: the thumb tracks the finger one to one.
    this.viewModel.onChange(this.valueAt(event.x));
  };

  private onTouchEnd = (): void => {
    this.release();
  };
}
