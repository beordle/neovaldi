import { DragAxis, DraggableComponent, DragSample, DragState } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { Track } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassChecker } from './GlassSwatch';
import { GlassTheme } from './GlassTheme';
import { sliderValueAfter } from './GlassValueKeys';

export const GRADIENT_SLIDER_HEIGHT = GLASS_METRICS.bar.slider;
/** The ring around the colour under the thumb. */
const RING = GLASS_METRICS.space(1) - 1;
/** How much larger the thumb is while a finger is on it. */
const HELD_SCALE = 1.14;

export interface GlassGradientSliderViewModel {
  /** From 0 to 1. */
  value: number;
  onChange: (value: number) => void;
  /** The finger lifted, or a key moved the value. */
  onCommit: () => void;
  /** What the track shows from its one end to the other. */
  gradient: string;
  /** The colour the thumb holds. */
  color: string;
  /** Whether the track shows a checkerboard through its gradient. */
  checkered?: boolean;
  accessibilityLabel: string;
  accessibilityValue: string;
  enabled: boolean;
  theme: GlassTheme;
}

interface GlassGradientSliderState extends DragState {}

/**
 * A slider whose track shows what each of its places gives, for a part of a colour. One of the
 * parts of the kit's colour picker. Its track runs from the left in either layout direction, as
 * the gradient on it does.
 */
export class GlassGradientSlider extends DraggableComponent<GlassGradientSliderViewModel, GlassGradientSliderState> {
  state: GlassGradientSliderState = { dragging: false, track: new Track(0, GRADIENT_SLIDER_HEIGHT / 2) };

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));
  /** The value when the finger landed, which a touch taken by a scroll goes back to. */
  private valueAtTouch = 0;

  private report(value: number): void {
    if (value !== this.viewModel.value) {
      this.viewModel.onChange(value);
    }
  }

  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || !this.viewModel.enabled || this.state.dragging) {
      return false;
    }
    const value = sliderValueAfter(press, this.viewModel.value);
    if (value === undefined) {
      return false;
    }
    if (value !== this.viewModel.value) {
      this.animate(GlassMotion.select, () => this.viewModel.onChange(value));
      this.viewModel.onCommit();
    }
    return true;
  }

  private follow(x: number): void {
    const { track } = this.state;
    if (track.measured) {
      this.report(track.valueAt(x));
    }
  }

  protected dragAxis(): DragAxis {
    return 'horizontal';
  }

  protected dragEnabled(): boolean {
    return this.viewModel.enabled;
  }

  protected onDragBegin(sample: DragSample): Partial<GlassGradientSliderState> {
    this.valueAtTouch = this.viewModel.value;
    this.follow(sample.x);
    return {};
  }

  protected onDragMove(sample: DragSample): void {
    this.follow(sample.x);
  }

  protected onDragEnd(): Partial<GlassGradientSliderState> {
    this.viewModel.onCommit();
    return {};
  }

  protected onDragCancel(): Partial<GlassGradientSliderState> {
    this.report(this.valueAtTouch);
    return {};
  }

  onRender(): void {
    const { value, gradient, color, checkered, accessibilityLabel, accessibilityValue, enabled, theme } = this.viewModel;
    const { track, dragging } = this.state;
    const reach = touchExtension(GRADIENT_SLIDER_HEIGHT);
    <view
      ref={this.keys}
      direction="ltr"
      width="100%"
      height={GRADIENT_SLIDER_HEIGHT}
      touchAreaExtensionTop={reach}
      touchAreaExtensionBottom={reach}
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={accessibilityValue}
      accessibilityStateDisabled={enabled ? undefined : true}
      onLayout={this.onTrackLayout}
      onTouch={enabled ? this.onDragTouch : undefined}
    >
      {checkered ? <GlassChecker width={track.length} height={GRADIENT_SLIDER_HEIGHT} borderRadius={pillRadius(GRADIENT_SLIDER_HEIGHT)} /> : undefined}
      <view
        key="gradient"
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        borderRadius={pillRadius(GRADIENT_SLIDER_HEIGHT)}
        background={gradient}
      />
      {track.measured ? (
        <view
          key="thumb"
          position="absolute"
          left={track.positionOf(value) - GRADIENT_SLIDER_HEIGHT / 2}
          top={0}
          width={GRADIENT_SLIDER_HEIGHT}
          height={GRADIENT_SLIDER_HEIGHT}
          borderRadius={pillRadius(GRADIENT_SLIDER_HEIGHT)}
          backgroundColor={color}
          borderWidth={RING}
          borderColor={theme.thumbFill}
          boxShadow={theme.knobShadow}
          scaleX={dragging ? HELD_SCALE : 1}
          scaleY={dragging ? HELD_SCALE : 1}
        />
      ) : undefined}
    </view>;
  }
}
