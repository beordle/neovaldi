import { DraggableComponent, DragSample, DragState } from './GlassDrag';
import { clamp, Track } from './GlassGeometry';
import { GlassMaterials } from './GlassMaterials';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const HEIGHT = 34;
const TRACK_HEIGHT = 8;
const THUMB_REST = { width: 28, height: 28 };
const THUMB_HELD = { width: 34, height: 32 };
const DEFAULT_MINIMUM_SPAN = 0.12;

type Thumb = 'lower' | 'upper';

interface Range {
  lower: number;
  upper: number;
}

export interface GlassRangeSliderViewModel {
  /** Lower bound of the selected range, from 0 to 1. */
  lower: number;
  /** Upper bound of the selected range, from 0 to 1. */
  upper: number;
  /** Called continuously while a bound changes. */
  onChange: (lower: number, upper: number) => void;
  /** Called once with the final range when the finger lifts. */
  onCommit?: (lower: number, upper: number) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Smallest allowed distance between the bounds. Defaults to 0.12. */
  minimumSpan?: number;
  accessibilityLabel?: string;
}

interface GlassRangeSliderState extends DragState {
  /** The thumb being dragged, if any. */
  heldThumb?: Thumb;
  /** The range under the finger, kept only while the owner's bounds do not follow it. */
  heldRange?: Range;
}

/**
 * A slider with two glass thumbs selecting a range. A touch grabs the nearest thumb, which goes
 * to the finger and turns into a clear droplet while held.
 *
 * Fills the width of its parent.
 */
export class GlassRangeSlider extends DraggableComponent<GlassRangeSliderViewModel, GlassRangeSliderState> {
  state: GlassRangeSliderState = { dragging: false, track: new Track() };

  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { track } = this.state;
    const { lower, upper } = this.liveRange();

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
      onLayout={this.onTrackLayout}
      onTouch={this.onDragTouch}
    >
      <view height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.22)'} />
      {track.measured ? (
        <OpticalView
          position="absolute"
          left={track.positionOf(lower)}
          top={(HEIGHT - TRACK_HEIGHT) / 2}
          width={Math.max(12, track.positionOf(upper) - track.positionOf(lower))}
          height={TRACK_HEIGHT}
          borderRadius={TRACK_HEIGHT / 2}
          backgroundColor={theme.accent}
          backgroundColorEnd="#30D158"
          gradAngle={0}
        />
      ) : undefined}
      {track.measured ? this.renderThumb('lower', lower) : undefined}
      {track.measured ? this.renderThumb('upper', upper) : undefined}
    </view>;
  }

  private renderThumb(thumb: Thumb, value: number): void {
    const { track } = this.state;
    const held = this.state.heldThumb === thumb;
    const size = held ? THUMB_HELD : THUMB_REST;
    <LiquidGlass
      {...(held ? GlassMaterials.lens : GlassMaterials.thumb)}
      key={thumb}
      position="absolute"
      left={0}
      top={(HEIGHT - size.height) / 2}
      // Moved by translation so following the finger never triggers a layout pass.
      translationX={clamp(track.positionOf(value) - size.width / 2, 0, track.length - size.width)}
      width={size.width}
      height={size.height}
      borderRadius={16}
    />;
  }

  /** The range on display: the finger's while the owner lags behind it, the owner's otherwise. */
  private liveRange(): Range {
    return this.state.heldRange ?? this.viewModel;
  }

  /**
   * Moves `thumb` to `x`, reports the range to the owner and returns the range to hold. An owner
   * that feeds the range straight back has already re-rendered the slider, which then holds none.
   */
  private follow(thumb: Thumb, x: number): Range | undefined {
    const live = this.liveRange();
    const span = this.viewModel.minimumSpan ?? DEFAULT_MINIMUM_SPAN;
    const value = this.state.track.valueAt(x);
    const lower = thumb === 'lower' ? Math.min(live.upper - span, value) : live.lower;
    const upper = thumb === 'upper' ? Math.max(live.lower + span, value) : live.upper;
    if (lower === live.lower && upper === live.upper) {
      return this.state.heldRange;
    }
    this.viewModel.onChange(lower, upper);
    return this.viewModel.lower === lower && this.viewModel.upper === upper ? undefined : { lower, upper };
  }

  protected onDragBegin(sample: DragSample): Partial<GlassRangeSliderState> {
    const { track } = this.state;
    if (!track.measured) {
      return {};
    }
    const { lower, upper } = this.liveRange();
    const value = track.valueAt(sample.x);
    const heldThumb = Math.abs(value - lower) <= Math.abs(value - upper) ? 'lower' : 'upper';
    return { heldThumb, heldRange: this.follow(heldThumb, sample.x) };
  }

  protected onDragMove(sample: DragSample): void {
    const { heldThumb } = this.state;
    if (heldThumb !== undefined) {
      this.setState({ heldRange: this.follow(heldThumb, sample.x) });
    }
  }

  protected onDragEnd(): Partial<GlassRangeSliderState> {
    if (this.state.heldThumb !== undefined) {
      const { lower, upper } = this.liveRange();
      this.viewModel.onCommit?.(lower, upper);
    }
    return { heldThumb: undefined, heldRange: undefined };
  }
}
