import { DragAxis, DraggableComponent, DragSample, DragState } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { clamp, SLIDER_HEIGHT, SLIDER_THUMB_REST, SLIDER_TRACK_HEIGHT, Track } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GlassMaterials } from './GlassMaterials';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { rangeAfter } from './GlassValueKeys';

const HEIGHT = SLIDER_HEIGHT;
const TRACK_HEIGHT = SLIDER_TRACK_HEIGHT;
const THUMB_REST = SLIDER_THUMB_REST;
const THUMB_HELD = { width: 40, height: 32 };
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
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
  /**
   * What a screen reader says of each thumb, which are two stops of keyboard focus. Each
   * defaults to `accessibilityLabel`, and the two are then told apart by their values alone.
   */
  lowerAccessibilityLabel?: string;
  upperAccessibilityLabel?: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
}

interface GlassRangeSliderState extends DragState {
  /** The thumb being dragged, if any. */
  heldThumb?: Thumb;
  /** The range under the finger, kept only while the owner's bounds do not follow it. */
  heldRange?: Range;
}

/**
 * A slider with two glass thumbs selecting a range. A touch grabs the nearest thumb, which goes
 * to the finger and turns into a clear droplet while held. Each thumb is a stop of keyboard
 * focus: the arrows move it a twentieth of the track, Home and End as far as it goes.
 *
 * Fills the width of its parent.
 */
export class GlassRangeSlider extends DraggableComponent<GlassRangeSliderViewModel, GlassRangeSliderState> {
  state: GlassRangeSliderState = { dragging: false, track: new Track() };

  private readonly themeSource = new GlassThemeSource(this);

  /** The range the owner had when the finger landed, which a touch taken by a scroll goes back to. */
  private rangeAtTouch?: Range;

  onRender(): void {
    const { accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const { track } = this.state;
    const { lower, upper } = this.liveRange();

    <view
      height={HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={10}
      touchAreaExtensionBottom={10}
      touchAreaExtensionLeft={12}
      touchAreaExtensionRight={12}
      opacity={disabled ? theme.disabledOpacity : undefined}
      onLayout={this.onTrackLayout}
      onTouch={disabled ? undefined : this.onDragTouch}
    >
      <view height={TRACK_HEIGHT} borderRadius={TRACK_HEIGHT / 2} backgroundColor={theme.railFill} />
      {track.measured ? (
        <OpticalView
          position="absolute"
          left={track.positionOf(lower)}
          top={(HEIGHT - TRACK_HEIGHT) / 2}
          width={Math.max(12, track.positionOf(upper) - track.positionOf(lower))}
          height={TRACK_HEIGHT}
          borderRadius={TRACK_HEIGHT / 2}
          backgroundColor={theme.accent}
        />
      ) : undefined}
      {track.measured ? this.renderThumb('lower', lower, theme) : undefined}
      {track.measured ? this.renderThumb('upper', upper, theme) : undefined}
      {track.measured ? this.renderStop('lower', lower, this.viewModel.lowerAccessibilityLabel ?? accessibilityLabel, disabled) : undefined}
      {track.measured ? this.renderStop('upper', upper, this.viewModel.upperAccessibilityLabel ?? accessibilityLabel, disabled) : undefined}
    </view>;
  }

  private readonly lowerKeys = new GlassFocusKeys(press => this.onKey('lower', press));
  private readonly upperKeys = new GlassFocusKeys(press => this.onKey('upper', press));

  /** A key pressed while `thumb` has keyboard focus. */
  private onKey(thumb: Thumb, press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false || this.state.dragging) {
      return false;
    }
    const { lower, upper } = this.viewModel;
    const range = rangeAfter(press, thumb, lower, upper, this.viewModel.minimumSpan ?? DEFAULT_MINIMUM_SPAN);
    if (range === undefined) {
      return false;
    }
    if (range.lower !== lower || range.upper !== upper) {
      this.animate(GlassMotion.select, () => {
        this.viewModel.onChange(range.lower, range.upper);
      });
      this.viewModel.onCommit?.(range.lower, range.upper);
    }
    return true;
  }

  /**
   * Where keyboard focus and a screen reader stop for `thumb`: an element the size of the thumb
   * at rest, over it, that draws nothing and takes no touch. The thumb itself is glass that
   * changes size and material under a finger; what is said of it stays put.
   */
  private renderStop(thumb: Thumb, value: number, label: string, disabled: boolean): void {
    const { track } = this.state;
    <view
      key={`${thumb}-stop`}
      ref={thumb === 'lower' ? this.lowerKeys : this.upperKeys}
      position="absolute"
      left={0}
      top={(HEIGHT - THUMB_REST.height) / 2}
      translationX={clamp(track.positionOf(value) - THUMB_REST.width / 2, 0, track.length - THUMB_REST.width)}
      width={THUMB_REST.width}
      height={THUMB_REST.height}
      borderRadius={THUMB_REST.height / 2}
      touchEnabled={false}
      accessibilityCategory="input"
      accessibilityLabel={label}
      accessibilityValue={`${Math.round(value * 100)}%`}
      accessibilityStateDisabled={disabled ? true : undefined}
    />;
  }

  private renderThumb(thumb: Thumb, value: number, theme: GlassTheme): void {
    const { track } = this.state;
    const held = this.state.heldThumb === thumb;
    const size = held ? THUMB_HELD : THUMB_REST;
    <LiquidGlass
      {...(held ? GlassMaterials.lens : GlassMaterials.thumb)}
      glassTint={held ? theme.lensTint : theme.thumbFill}
      boxShadow={held ? undefined : theme.knobShadow}
      key={thumb}
      position="absolute"
      left={0}
      top={(HEIGHT - size.height) / 2}
      // Moved by translation so following the finger never triggers a layout pass.
      translationX={clamp(track.positionOf(value) - size.width / 2, 0, track.length - size.width)}
      width={size.width}
      height={size.height}
      borderRadius={size.height / 2}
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

  protected dragAxis(): DragAxis {
    return 'horizontal';
  }

  protected dragEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  protected onDragBegin(sample: DragSample): Partial<GlassRangeSliderState> {
    const { track } = this.state;
    if (!track.measured) {
      return {};
    }
    const { lower, upper } = this.liveRange();
    this.rangeAtTouch = { lower, upper };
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

  /** The page scrolled away with the finger: the range goes back, and nothing is committed. */
  protected onDragCancel(): Partial<GlassRangeSliderState> {
    const before = this.rangeAtTouch;
    if (this.state.heldThumb !== undefined && before !== undefined) {
      const { lower, upper } = this.liveRange();
      if (lower !== before.lower || upper !== before.upper) {
        this.viewModel.onChange(before.lower, before.upper);
      }
    }
    return { heldThumb: undefined, heldRange: undefined };
  }
}
