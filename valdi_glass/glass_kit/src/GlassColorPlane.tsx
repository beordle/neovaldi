import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragGesture, DragSample } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { clamp } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPlanePoint, planePointAfter } from './GlassPlanePoint';
import { GlassTheme } from './GlassTheme';

export interface GlassColorPlaneViewModel {
  /** Where the mark is; undefined while the colour is nowhere on the plane. */
  point?: GlassPlanePoint;
  onChange: (point: GlassPlanePoint) => void;
  /** The finger lifted, or a key moved the mark. */
  onCommit: () => void;
  /** How far one press of an arrow goes, across and down. */
  step: GlassPlanePoint;
  height: number;
  /** The mark: a ring around the point, or a frame of the size of one step, for a plane of cells. */
  mark: 'ring' | 'cell';
  /** The colour at the mark. */
  color: string;
  accessibilityLabel: string;
  accessibilityValue: string;
  enabled: boolean;
  theme: GlassTheme;
  /** What the plane shows, laid over all of it. */
  children?: unknown;
}

interface GlassColorPlaneState {
  width: number;
  held: boolean;
}

const RING_SIZE = GLASS_METRICS.height.pill;
const RING_BORDER = GLASS_METRICS.space(1) - 1;
const HELD_SCALE = 1.2;
const RADIUS = GLASS_METRICS.radius.inset;

/**
 * An area a finger picks a point of, going to the finger as it lands and following it: a part of
 * the kit's colour picker. It lies along the page's scroll as well as across it, so while a
 * finger is on it the page stays. Its left is the left of the screen in either layout direction.
 */
export class GlassColorPlane extends StatefulComponent<GlassColorPlaneViewModel, GlassColorPlaneState> {
  state: GlassColorPlaneState = { width: 0, held: false };

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));
  private readonly drag = new DragGesture(this, {
    claimsScroll: true,
    onBegin: sample => {
      this.setState({ held: true });
      this.follow(sample);
    },
    onMove: sample => this.follow(sample),
    onEnd: () => {
      this.setState({ held: false });
      this.viewModel.onCommit();
    },
  });

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  private follow(sample: DragSample): void {
    const { width } = this.state;
    const { height, point } = this.viewModel;
    if (width <= 0) {
      return;
    }
    const next = { x: clamp(sample.x / width, 0, 1), y: clamp(sample.y / height, 0, 1) };
    if (point === undefined || next.x !== point.x || next.y !== point.y) {
      this.viewModel.onChange(next);
    }
  }

  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || !this.viewModel.enabled || this.state.held) {
      return false;
    }
    const { point, step } = this.viewModel;
    const next = planePointAfter(press, point ?? { x: step.x / 2, y: step.y / 2 }, step);
    if (next === undefined) {
      return false;
    }
    this.animate(GlassMotion.select, () => this.viewModel.onChange(next));
    this.viewModel.onCommit();
    return true;
  }

  onRender(): void {
    const { height, accessibilityLabel, accessibilityValue, enabled } = this.viewModel;
    <view
      ref={this.keys}
      direction="ltr"
      width="100%"
      height={height}
      accessibilityCategory="input"
      accessibilityNavigation="leaf"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={accessibilityValue}
      accessibilityStateDisabled={enabled ? undefined : true}
      onLayout={this.onLayout}
      onTouch={enabled ? this.drag.handlers.onTouch : undefined}
      onDrag={enabled ? this.drag.handlers.onDrag : undefined}
    >
      <view key="field" position="absolute" left={0} top={0} width="100%" height="100%" borderRadius={RADIUS} slowClipping={true}>
        <slot />
      </view>
      {this.renderMark()}
    </view>;
  }

  private renderMark(): void {
    const { point, height, step, mark, color, theme } = this.viewModel;
    const { width, held } = this.state;
    if (point === undefined || width <= 0) {
      return;
    }
    const ring = mark === 'ring';
    const markWidth = ring ? RING_SIZE : step.x * width;
    const markHeight = ring ? RING_SIZE : step.y * height;
    const scale = held ? HELD_SCALE : 1;
    <view
      key="mark"
      position="absolute"
      left={point.x * width - markWidth / 2}
      top={point.y * height - markHeight / 2}
      width={markWidth}
      height={markHeight}
      borderRadius={ring ? RING_SIZE / 2 : GLASS_METRICS.space(1)}
      backgroundColor={color}
      borderWidth={RING_BORDER}
      borderColor={theme.thumbFill}
      boxShadow={theme.knobShadow}
      scaleX={scale}
      scaleY={scale}
      touchEnabled={false}
    />;
  }
}
