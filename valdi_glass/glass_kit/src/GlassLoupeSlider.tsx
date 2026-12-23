import { DragAxis, DraggableComponent, DragSample, DragState } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { clamp, SLIDER_HEIGHT, SLIDER_THUMB_REST, SLIDER_TRACK_HEIGHT, Track } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GlassMaterials } from './GlassMaterials';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { sliderValueAfter } from './GlassValueKeys';

const HEIGHT = SLIDER_HEIGHT;
const TRACK_HEIGHT = SLIDER_TRACK_HEIGHT;
const TICK_WIDTH = 4;
/** A thumb released within this distance of a tick snaps onto it, as a fraction of the track. */
const TICK_SNAP_DISTANCE = 0.045;
const THUMB_REST = SLIDER_THUMB_REST;
const THUMB_LIFTED = { width: 52, height: 38 };

export interface GlassLoupeSliderViewModel {
  /** Current value, from 0 to 1. */
  value: number;
  /** Called continuously while the value changes. */
  onChange: (value: number) => void;
  /** Called once with the final value when the finger lifts. */
  onCommit?: (value: number) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Number of evenly spaced tick marks, including both ends. Defaults to none. */
  tickCount?: number;
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
}

interface GlassLoupeSliderState extends DragState {
  /** The value under the finger, kept only while the owner's `value` does not follow it. */
  heldValue?: number;
}

/**
 * A thin-track slider whose thumb goes to the finger when it lands and turns into a magnifying
 * glass droplet while held.
 *
 * Fills the width of its parent.
 */
export class GlassLoupeSlider extends DraggableComponent<GlassLoupeSliderViewModel, GlassLoupeSliderState> {
  state: GlassLoupeSliderState = { dragging: false, track: new Track() };

  private readonly themeSource = new GlassThemeSource(this);

  /** The value the owner had when the finger landed, which a touch taken by a scroll goes back to. */
  private valueAtTouch?: number;

  onRender(): void {
    const { accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const { track, dragging } = this.state;
    const value = this.liveValue();
    const thumb = dragging ? THUMB_LIFTED : THUMB_REST;

    <view
      height={HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={8}
      touchAreaExtensionBottom={8}
      touchAreaExtensionLeft={12}
      touchAreaExtensionRight={12}
      ref={this.keys}
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(value * 100)}%`}
      accessibilityStateDisabled={disabled ? true : undefined}
      opacity={disabled ? theme.disabledOpacity : undefined}
      onLayout={this.onTrackLayout}
      onTouch={disabled ? undefined : this.onDragTouch}
    >
      <view height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.railFill}>
        <OpticalView
          width={Math.max(TRACK_HEIGHT, track.positionOf(value))}
          height={TRACK_HEIGHT}
          borderRadius={TRACK_HEIGHT / 2}
          backgroundColor={theme.accent}
        />
      </view>
      {this.renderTicks(theme)}
      {track.measured ? (
        <LiquidGlass
          {...(dragging ? GlassMaterials.lens : GlassMaterials.thumb)}
          glassTint={dragging ? theme.lensTint : theme.thumbFill}
          boxShadow={dragging ? undefined : theme.knobShadow}
          position="absolute"
          left={0}
          top={(HEIGHT - thumb.height) / 2}
          // Moved by translation so following the finger never triggers a layout pass.
          translationX={clamp(track.positionOf(value) - thumb.width / 2, 0, track.length - thumb.width)}
          width={thumb.width}
          height={thumb.height}
          borderRadius={thumb.height / 2}
        />
      ) : undefined}
    </view>;
  }

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));

  /**
   * A key pressed while the slider has keyboard focus. A slider with ticks goes from one tick
   * to the next, one without by a twentieth of the track.
   */
  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false || this.state.dragging) {
      return false;
    }
    const ticks = (this.viewModel.tickCount ?? 0) - 1;
    const value = sliderValueAfter(press, this.viewModel.value, ticks >= 1 ? 1 / ticks : undefined);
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

  private renderTicks(theme: GlassTheme): void {
    const { track } = this.state;
    const tickCount = this.viewModel.tickCount ?? 0;
    if (!track.measured || tickCount < 2) {
      return;
    }
    for (let tick = 0; tick < tickCount; tick++) {
      <view
        key={`tick-${tick}`}
        position="absolute"
        left={(tick * (track.length - TICK_WIDTH)) / (tickCount - 1)}
        top={(HEIGHT - TRACK_HEIGHT) / 2}
        width={TICK_WIDTH}
        height={TRACK_HEIGHT}
        borderRadius={TICK_WIDTH / 2}
        backgroundColor={theme.separator}
      />;
    }
  }

  /** The value on display: the finger's while the owner lags behind it, the owner's otherwise. */
  private liveValue(): number {
    return this.state.heldValue ?? this.viewModel.value;
  }

  /** The value itself, or the tick next to it when it lies within snapping distance of one. */
  private snapped(value: number): number {
    const steps = (this.viewModel.tickCount ?? 0) - 1;
    if (steps < 1) {
      return value;
    }
    const nearest = Math.round(value * steps) / steps;
    return Math.abs(nearest - value) < TICK_SNAP_DISTANCE ? nearest : value;
  }

  /**
   * Reports `value` to the owner and returns the state showing it. An owner that feeds the value
   * straight back has already re-rendered the slider, which then holds nothing.
   */
  private show(value: number): Partial<GlassLoupeSliderState> {
    if (value !== this.liveValue()) {
      this.viewModel.onChange(value);
    }
    return { heldValue: this.viewModel.value === value ? undefined : value };
  }

  private follow(x: number): Partial<GlassLoupeSliderState> {
    const { track } = this.state;
    return track.measured ? this.show(track.valueAt(x)) : {};
  }

  protected dragAxis(): DragAxis {
    return 'horizontal';
  }

  protected dragEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  protected onDragBegin(sample: DragSample): Partial<GlassLoupeSliderState> {
    this.valueAtTouch = this.liveValue();
    return this.follow(sample.x);
  }

  protected onDragMove(sample: DragSample): void {
    this.setState(this.follow(sample.x));
  }

  /** Drops the thumb, pulling it onto a tick when it was released close to one. */
  protected onDragEnd(): Partial<GlassLoupeSliderState> {
    const value = this.snapped(this.liveValue());
    this.show(value);
    this.viewModel.onCommit?.(value);
    return { heldValue: undefined };
  }

  /** The page scrolled away with the finger: the value goes back, and nothing is committed. */
  protected onDragCancel(): Partial<GlassLoupeSliderState> {
    if (this.valueAtTouch !== undefined) {
      this.show(this.valueAtTouch);
    }
    return { heldValue: undefined };
  }
}
