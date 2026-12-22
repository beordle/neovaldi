import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { clamp } from './GlassGeometry';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const DEFAULT_HEIGHT = 40;
/** Gap between the track edge and the selection pill. */
const INSET = 3;
/** How far past the first and last segment the pill may be dragged, in segments. */
const DRAG_OVERSHOOT = 0.06;

export interface GlassSegmentedControlViewModel {
  labels: string[];
  selectedIndex: number;
  onChange: (index: number) => void;
  theme: GlassTheme;
  /** Track height in points. Defaults to 40. */
  height?: number;
}

interface GlassSegmentedControlState {
  /** Measured track width; 0 until the first layout pass. */
  trackWidth: number;
  /** Pill position in segments while a drag is in progress. */
  dragPosition?: number;
  /** 0 at rest, 1 while the pill is lifted off the track by a drag. */
  lift: number;
}

/**
 * A row of mutually exclusive segments with a glass selection pill. The pill follows the finger
 * while dragged and swells into a droplet; it springs to the nearest segment on release.
 *
 * Fills the width of its parent.
 */
export class GlassSegmentedControl extends StatefulComponent<
  GlassSegmentedControlViewModel,
  GlassSegmentedControlState
> {
  state: GlassSegmentedControlState = { trackWidth: 0, lift: 0 };

  /** Distance from the finger to the pill's center when the drag began, in segments. */
  private grabOffset = 0;

  onRender(): void {
    const { labels, selectedIndex, theme } = this.viewModel;
    const { lift } = this.state;
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;
    const position = this.state.dragPosition ?? selectedIndex;
    const highlighted = clamp(Math.round(position), 0, labels.length - 1);
    const segmentWidth = this.segmentWidth();
    const pillHeight = height - INSET * 2 + lift * 5;
    const fontSize = height >= DEFAULT_HEIGHT ? 13 : 12;

    <view
      height={height}
      borderRadius={height / 2}
      backgroundColor={theme.trackFill}
      flexDirection="row"
      paddingLeft={INSET}
      paddingRight={INSET}
      touchAreaExtensionTop={6}
      touchAreaExtensionBottom={6}
      accessibilityCategory="button"
      accessibilityLabel={labels[highlighted]}
      onLayout={this.onLayout}
      onTap={this.onTap}
      onDrag={this.onDrag}
    >
      {segmentWidth > 0 ? (
        <LiquidGlass
          position="absolute"
          left={INSET + position * segmentWidth - lift * 3}
          top={(height - pillHeight) / 2}
          width={segmentWidth + lift * 6}
          height={pillHeight}
          borderRadius={pillHeight / 2}
          glassBlurRadius={Math.max(0.08, 0.55 * (1 - lift * 0.88))}
          glassTint={theme.isLight ? theme.selectionTint : `rgba(255,255,255,${(0.2 - lift * 0.08).toFixed(2)})`}
          bevelWidth={6 + lift * 8}
          refractStrength={7 + lift * 14}
          rimIntensity={0.82 + lift * 0.45}
          edrSpecularGain={1.35 + lift * 1.2}
        />
      ) : undefined}
      {labels.forEach((label, index) => {
        <layout key={`segment-${index}`} flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center">
          <label
            value={label}
            font={index === highlighted ? systemBoldFont(fontSize) : systemFont(fontSize)}
            textAlign="center"
            color={index === highlighted ? theme.primaryText : theme.secondaryText}
            height={fontSize + 5}
          />
        </layout>;
      })}
    </view>;
  }

  private segmentWidth(): number {
    const count = this.viewModel.labels.length;
    return count > 0 ? Math.max(0, this.state.trackWidth - INSET * 2) / count : 0;
  }

  private lastIndex(): number {
    return Math.max(0, this.viewModel.labels.length - 1);
  }

  private select(index: number): void {
    this.animate(GlassMotion.select, () => {
      this.setState({ dragPosition: undefined, lift: 0 });
      if (index !== this.viewModel.selectedIndex) {
        this.viewModel.onChange(index);
      }
    });
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.trackWidth) {
      this.setState({ trackWidth: frame.width });
    }
  };

  private onTap = (event: TouchEvent): void => {
    const segmentWidth = this.segmentWidth();
    if (segmentWidth <= 0) {
      return;
    }
    this.select(clamp(Math.floor((event.x - INSET) / segmentWidth), 0, this.lastIndex()));
  };

  private onDrag = (event: DragEvent): void => {
    const segmentWidth = this.segmentWidth();
    if (segmentWidth <= 0) {
      return;
    }
    const lastIndex = this.lastIndex();
    const fingerPosition = (event.x - INSET) / segmentWidth - 0.5;
    if (this.state.dragPosition === undefined) {
      // Keep the pill where it is under the finger instead of centering it on the touch.
      this.grabOffset = this.viewModel.selectedIndex - fingerPosition;
    }
    const position = clamp(fingerPosition + this.grabOffset, -DRAG_OVERSHOOT, lastIndex + DRAG_OVERSHOOT);
    const nearest = clamp(Math.round(position), 0, lastIndex);

    if (event.state === TouchEventState.Ended) {
      this.select(nearest);
      return;
    }
    if (this.state.dragPosition === undefined) {
      this.animate(GlassMotion.press, () => {
        this.setState({ lift: 1 });
      });
    }
    // Not animated: the pill tracks the finger one to one. The selection is committed on release.
    this.setState({ dragPosition: position });
  };
}
