import { DragAxis, DraggableComponent, DragSample, DragState } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { clamp, rubberBand, Track } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GLASS_METRICS, touchExtension } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { sliderValueAfter } from './GlassValueKeys';

const TRACK_HEIGHT = GLASS_METRICS.bar.slider;
/** The fill never gets narrower than a circle-ish cap, so it stays visible at 0. */
const MIN_FILL_WIDTH = 14;
/** How far the fill may stretch past the far end while over-dragged, in points. */
const MAX_OVERSHOOT = 10;
/** How much taller the capsule gets while a finger is on it. */
const HELD_SCALE = 1.1;

export interface GlassSliderViewModel {
  /** Current value, from 0 to 1. */
  value: number;
  /** Called continuously while the value changes. */
  onChange: (value: number) => void;
  /** Called once with the final value when the finger lifts. */
  onCommit?: (value: number) => void;
  /**
   * Called when a scroll took the touch, after `onChange` with the value from before it. An owner that
   * holds the value under the finger apart from the committed one lets go of it here.
   */
  onCancel?: () => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Restricts the value to multiples of this fraction of the track. Defaults to continuous. */
  step?: number;
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
}

interface GlassSliderState extends DragState {
  /** The value under the finger, kept only while the owner's `value` does not follow it. */
  heldValue?: number;
  /** Rubber-band stretch past the far end while over-dragged, in points. */
  overshoot: number;
}

/**
 * A capsule slider whose fill goes to the finger when it lands, follows it one to one and
 * rubber-bands past the far end. With keyboard focus, the arrows move it a step (its own, or a
 * twentieth of the track), Home and End to its ends.
 *
 * Fills the width of its parent.
 */
export class GlassSlider extends DraggableComponent<GlassSliderViewModel, GlassSliderState> {
  state: GlassSliderState = { dragging: false, track: new Track(), overshoot: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  /** The value the owner had when the finger landed, which a touch taken by a scroll goes back to. */
  private valueAtTouch?: number;

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));

  /** A key pressed while the slider has keyboard focus: the value moves, and is committed, as a finger that lifted would have it. */
  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false || this.state.dragging) {
      return false;
    }
    const value = sliderValueAfter(press, this.viewModel.value, this.viewModel.step);
    if (value === undefined) {
      return false;
    }
    if (value !== this.viewModel.value) {
      this.animate(GlassMotion.select, () => {
        this.viewModel.onChange(value);
      });
      this.viewModel.onCommit?.(value);
    }
    return true;
  }

  onRender(): void {
    const { accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const { track, overshoot, dragging } = this.state;
    const value = this.liveValue();
    const fillWidth = clamp(track.positionOf(value) + overshoot, MIN_FILL_WIDTH, track.length + MAX_OVERSHOOT);

    <view
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={theme.trackFill}
      scaleY={dragging ? HELD_SCALE : 1}
      touchAreaExtensionTop={Math.max(10, touchExtension(TRACK_HEIGHT))}
      touchAreaExtensionBottom={Math.max(10, touchExtension(TRACK_HEIGHT))}
      touchAreaExtensionLeft={6}
      touchAreaExtensionRight={6}
      ref={this.keys}
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(value * 100)}%`}
      accessibilityStateDisabled={disabled ? true : undefined}
      opacity={disabled ? theme.disabledOpacity : undefined}
      onLayout={this.onTrackLayout}
      onTouch={disabled ? undefined : this.onDragTouch}
    >
      {track.measured ? (
        <OpticalView width={fillWidth} height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.accent} />
      ) : undefined}
    </view>;
  }

  /** The value on display: the finger's while the owner lags behind it, the owner's otherwise. */
  private liveValue(): number {
    return this.state.heldValue ?? this.viewModel.value;
  }

  /**
   * Reports the value under `x` to the owner and returns the state showing it. An owner that
   * feeds the value straight back has already re-rendered the slider, which then holds nothing.
   */
  private follow(x: number): Partial<GlassSliderState> {
    const { track } = this.state;
    if (!track.measured) {
      return {};
    }
    const value = track.valueAt(x, this.viewModel.step);
    if (value !== this.liveValue()) {
      this.viewModel.onChange(value);
    }
    return {
      heldValue: this.viewModel.value === value ? undefined : value,
      overshoot: rubberBand(Math.max(0, x - track.length), MAX_OVERSHOOT),
    };
  }

  protected dragAxis(): DragAxis {
    return 'horizontal';
  }

  protected dragEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  protected onDragBegin(sample: DragSample): Partial<GlassSliderState> {
    this.valueAtTouch = this.liveValue();
    return this.follow(sample.x);
  }

  protected onDragMove(sample: DragSample): void {
    this.setState(this.follow(sample.x));
  }

  protected onDragEnd(): Partial<GlassSliderState> {
    const value = this.liveValue();
    this.viewModel.onCommit?.(value);
    return { heldValue: undefined, overshoot: 0 };
  }

  /** The page scrolled away with the finger: the value goes back, and nothing is committed. */
  protected onDragCancel(): Partial<GlassSliderState> {
    const value = this.valueAtTouch;
    if (value !== undefined && value !== this.liveValue()) {
      this.viewModel.onChange(value);
    }
    this.viewModel.onCancel?.();
    return { heldValue: undefined, overshoot: 0 };
  }
}
