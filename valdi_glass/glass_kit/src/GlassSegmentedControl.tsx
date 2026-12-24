import { Component } from 'valdi_core/src/Component';
import { DragAxis, DraggableComponent, DragRelease, DragSample, DragState } from './GlassDrag';
import { clamp, rubberBand, Track } from './GlassGeometry';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** The track's default height, and the gap between its edge and the selection pill. */
const { height: DEFAULT_HEIGHT, inset: INSET } = GLASS_CONTROL_SIZES.segmentedControl;
/** How far past the first and last segment the pill stretches when dragged, in segments. */
const DRAG_OVERSHOOT = 0.06;
/** How far ahead a flick carries the pill when it is released, in seconds of its velocity. */
const FLICK_PROJECTION = 0.12;

export interface GlassSegmentedControlViewModel {
  labels: string[];
  selectedIndex: number;
  onChange: (index: number) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What a screen reader says of the control as a whole; each segment says its own label. */
  accessibilityLabel?: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Track height in points. Defaults to 40. */
  height?: number;
}

interface GlassSegmentedControlState extends DragState {
  /** Pill position in segments while a finger holds the pill. */
  dragPosition?: number;
}

/**
 * A row of mutually exclusive segments with a glass selection pill. A touch on the pill lifts it
 * into a droplet that follows the finger and springs to the nearest segment on release; a tap on
 * another segment selects it. Each segment is a `radio`: with keyboard focus on one, the host
 * moves focus to its neighbour on the arrows, or to an end on Home and End, and selects it.
 *
 * Fills the width of its parent.
 */
export class GlassSegmentedControl extends DraggableComponent<
  GlassSegmentedControlViewModel,
  GlassSegmentedControlState
> {
  state: GlassSegmentedControlState = { dragging: false, track: new Track(0, INSET) };

  /** Distance from the finger to the pill's center when the finger landed, in segments. */
  private grabOffset = 0;

  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { labels, selectedIndex } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const { dragPosition } = this.state;
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;
    const lifted = dragPosition !== undefined;
    const position = dragPosition ?? selectedIndex;
    const highlighted = clamp(Math.round(position), 0, labels.length - 1);
    const segmentWidth = this.segmentWidth();
    const pillHeight = height - INSET * 2 + (lifted ? 5 : 0);
    const pillWidth = segmentWidth + (lifted ? 6 : 0);
    // The touch area of the track and of each segment is the smallest touch target high.
    const reach = touchExtension(height);

    <view
      height={height}
      borderRadius={pillRadius(height)}
      backgroundColor={theme.trackFill}
      flexDirection="row"
      paddingLeft={INSET}
      paddingRight={INSET}
      touchAreaExtensionTop={reach}
      touchAreaExtensionBottom={reach}
      accessibilityLabel={this.viewModel.accessibilityLabel}
      accessibilityStateDisabled={disabled ? true : undefined}
      opacity={disabled ? theme.disabledOpacity : undefined}
      onLayout={this.onTrackLayout}
      onTouch={disabled ? undefined : this.onDragTouch}
    >
      {segmentWidth > 0 ? (
        <LiquidGlass
          {...(lifted ? GlassMaterials.lens : GlassMaterials.selection)}
          // On a light theme the lifted pill keeps its tint, so the label under it stays readable.
          glassTint={lifted && !theme.isLight ? theme.lensTint : theme.selectionTint}
          position="absolute"
          left={INSET + (position + 0.5) * segmentWidth - pillWidth / 2}
          top={(height - pillHeight) / 2}
          width={pillWidth}
          height={pillHeight}
          borderRadius={pillRadius(pillHeight)}
        />
      ) : undefined}
      {labels.forEach((label, index) => {
        <GlassSegment
          key={`segment-${index}`}
          index={index}
          label={label}
          selected={index === selectedIndex}
          highlighted={index === highlighted}
          compact={height < DEFAULT_HEIGHT}
          onLens={lifted && !theme.isLight}
          enabled={!disabled}
          touchReach={reach}
          theme={theme}
          onSelect={this.onSelect}
        />;
      })}
    </view>;
  }

  private segmentWidth(): number {
    const count = this.viewModel.labels.length;
    return count > 0 ? this.state.track.span / count : 0;
  }

  private lastIndex(): number {
    return Math.max(0, this.viewModel.labels.length - 1);
  }

  /** Where the pill sits when the finger holding it is at `x`, in segments. */
  private pillPosition(x: number): number {
    const lastIndex = this.lastIndex();
    const position = (x - INSET) / this.segmentWidth() - 0.5 + this.grabOffset;
    if (position < 0) {
      return rubberBand(position, DRAG_OVERSHOOT);
    }
    return position > lastIndex ? lastIndex + rubberBand(position - lastIndex, DRAG_OVERSHOOT) : position;
  }

  /** Runs inside the tap animation of the segment, so the pill springs to it. */
  private onSelect = (index: number): void => {
    if (index !== this.viewModel.selectedIndex) {
      this.viewModel.onChange(index);
    }
  };

  protected dragAxis(): DragAxis {
    return 'horizontal';
  }

  protected dragEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  /** Grabs the pill when the finger lands on it; a touch elsewhere is left to the segments. */
  protected onDragBegin(sample: DragSample): Partial<GlassSegmentedControlState> {
    const segmentWidth = this.segmentWidth();
    const { selectedIndex } = this.viewModel;
    if (segmentWidth <= 0 || Math.floor((sample.x - INSET) / segmentWidth) !== selectedIndex) {
      return {};
    }
    // Keep the pill where it is under the finger instead of centering it on the touch.
    this.grabOffset = selectedIndex - ((sample.x - INSET) / segmentWidth - 0.5);
    return { dragPosition: selectedIndex };
  }

  protected onDragMove(sample: DragSample): void {
    if (this.state.dragPosition !== undefined) {
      // The selection is committed on release.
      this.setState({ dragPosition: this.pillPosition(sample.x) });
    }
  }

  /** Drops the pill on the segment it is nearest to, or the next one along a flick. */
  protected onDragEnd(release: DragRelease): Partial<GlassSegmentedControlState> {
    const { dragPosition } = this.state;
    if (dragPosition !== undefined) {
      const flick = clamp((release.velocityX * FLICK_PROJECTION) / this.segmentWidth(), -0.5, 0.5);
      this.onSelect(clamp(Math.round(dragPosition + flick), 0, this.lastIndex()));
    }
    return { dragPosition: undefined };
  }

  /** The page scrolled away with the finger: the pill goes back, and nothing is chosen. */
  protected onDragCancel(): Partial<GlassSegmentedControlState> {
    return { dragPosition: undefined };
  }
}

interface GlassSegmentViewModel {
  index: number;
  label: string;
  /** Whether this is the owner's selected segment, which the pill rests on. */
  selected: boolean;
  /** Whether the pill is over this segment right now. */
  highlighted: boolean;
  /** Whether the track is shorter than the default, which sets the labels one type step smaller. */
  compact: boolean;
  /** Whether the pill over this segment is a clear lens, which takes the text colour of the track under it. */
  onLens: boolean;
  /** Whether the control can be used; the track dims as a whole, so a segment only stops taking taps. */
  enabled: boolean;
  /** How far the segment's touch area reaches above and below it. */
  touchReach: number;
  theme: GlassTheme;
  onSelect: (index: number) => void;
}

/**
 * One segment. An unselected segment dims under the finger and selects itself when tapped; the
 * selected one leaves its touches to the pill.
 */
class GlassSegment extends Component<GlassSegmentViewModel> {
  onRender(): void {
    const { label, selected, enabled } = this.viewModel;
    if (selected || !enabled) {
      <view
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        justifyContent="center"
        accessibilityCategory="radio"
        accessibilityLabel={label}
        accessibilityStateSelected={selected}
      >
        {this.renderLabel()}
      </view>;
      return;
    }
    <GlassPressable
      flexGrow={1}
      flexShrink={1}
      flexBasis={0}
      justifyContent="center"
      touchAreaExtensionTop={this.viewModel.touchReach}
      touchAreaExtensionBottom={this.viewModel.touchReach}
      accessibilityCategory="radio"
      accessibilityLabel={label}
      accessibilityStateSelected={false}
      onTap={this.onTap}
    >
      {this.renderLabel()}
    </GlassPressable>;
  }

  private renderLabel(): void {
    const { label, highlighted, compact, onLens, theme } = this.viewModel;
    const { type } = GLASS_METRICS;
    const style = compact ? (highlighted ? type.labelStrong : type.label) : highlighted ? type.bodyStrong : type.body;
    <label
      {...style}
      value={label}
      textAlign="center"
      color={highlighted ? (onLens ? theme.primaryText : theme.selectionText) : theme.secondaryText}
    />;
  }

  private onTap = (): void => {
    this.viewModel.onSelect(this.viewModel.index);
  };
}
