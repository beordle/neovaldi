import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { GeometricPath, GeometricPathBuilder, GeometricPathScaleType } from 'valdi_core/src/GeometricPath';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { HoverEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassChartSlice, GlassPoint, chartColor, chartNumber, gatheredSlices, movedPlace, ringArcs, ringSector, sliceAt, textRoom } from './GlassChart';
import { LEGEND_MARK } from './GlassChartLegend';
import { DragGesture } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { SERIES_COLOR_COUNT } from './GlassSeriesColors';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { valueMoveOf } from './GlassValueKeys';

const { radius, spacing, type } = GLASS_METRICS;
const DEFAULT_SIZE = GLASS_METRICS.space(35);
/** How thick the ring is, as a part of its diameter. */
const THICKNESS = 0.14;
/** Between two slices, in points: the card shows through. */
const GAP = 2;
const ROW_HEIGHT = GLASS_METRICS.height.pill;
const ROW_PADDING = spacing.gap;
const SHARE_WIDTH = GLASS_METRICS.space(9);
const LABEL_SIZE = GLASS_METRICS.base.typeSize - 1;
/** How opaque the slices beside the one being read are. */
const BESIDE = 0.35;

export interface GlassDonutChartViewModel {
  /** The parts, in the order they are to be shown; give another array when a value changes. */
  slices: readonly GlassChartSlice[];
  /** What a screen reader says the chart shows. Its value is the slice being read, or the sum. */
  accessibilityLabel: string;
  /** Written under the sum in the middle while no slice is read: what it is a sum of. */
  totalLabel: string;
  /** What the slices after the first five are gathered under when there are more than six. Left out, each is shown, those after the sixth without a colour of their own. */
  restLabel?: string;
  /** Diameter of the ring in points. Defaults to 140. */
  size?: number;
  /** Writes a value. Defaults to `1,284`, `12.9K`, `4.2M`. */
  formatValue?: (value: number) => string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassDonutChartState {
  width: number;
  /** The slice being read. None: the sum is told. */
  reading?: number;
}

/**
 * Which columns a legend `room` points wide has beside the names, which it never goes without:
 * the share goes first, then the value. The middle of the ring tells both of the slice being read.
 */
export function donutColumns(rows: readonly { name: string; value: string }[], room: number): { value: boolean; share: boolean } {
  const widest = (texts: string[]): number => Math.max(0, ...texts.map(text => textRoom(text, LABEL_SIZE)));
  const names = ROW_PADDING * 2 + LEGEND_MARK + spacing.gap + widest(rows.map(({ name }) => name));
  const values = names + spacing.gap + widest(rows.map(({ value }) => value));
  return { value: room >= values, share: room >= values + SHARE_WIDTH };
}

function outlined(points: readonly GlassPoint[], size: number): GeometricPath {
  const builder = new GeometricPathBuilder(size, size, GeometricPathScaleType.Fill);
  points.forEach(({ x, y }, index) => (index === 0 ? builder.moveTo(x, y) : builder.lineTo(x, y)));
  return builder.close().build();
}

/** The height of a donut chart of `sliceCount` slices: that of its ring or of its legend, whichever is higher. */
export function donutChartHeight(sliceCount: number, size = DEFAULT_SIZE): number {
  return Math.max(size, sliceCount * ROW_HEIGHT);
}

/**
 * The parts of a whole, as a ring with their sum in the middle and a legend beside it that says
 * each part's value and share. Fills the width of its parent. Pointing at a part, in the
 * ring or in the legend, touching it in the ring or the arrow keys read it, and the middle tells it.
 *
 * For a few parts that differ plainly. To compare parts that are close, use a `GlassBarChart`.
 */
export class GlassDonutChart extends StatefulComponent<GlassDonutChartViewModel, GlassDonutChartState> {
  state: GlassDonutChartState = { width: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keys = new GlassFocusKeys(press => {
    const move = valueMoveOf(press);
    const { length } = this.slices();
    if (move === undefined || length === 0) {
      return false;
    }
    // Down the legend is on: an arrow down is the next slice, where for a value it is the one before.
    const along = press.key === 'ArrowUp' || press.key === 'ArrowDown' ? -(move as number) : move;
    this.read(this.state.reading === undefined ? 0 : movedPlace(this.state.reading, along, length));
    return true;
  });
  private readingBefore?: number;
  /** The slice of the ring the pointer is on. */
  private hoveredSlice?: number;
  private readonly drag = new DragGesture(this, {
    axis: 'horizontal',
    onPress: pressed => {
      if (pressed) {
        this.readingBefore = this.state.reading;
      }
    },
    onBegin: ({ x, y }) => this.readAt(x, y),
    onMove: ({ x, y }) => this.readAt(x, y),
    onEnd: () => {},
    onCancel: () => this.read(this.readingBefore),
  });
  /** Kept while the slices are the same, so that reading one builds no path anew. */
  private drawn?: { key: string; paths: (GeometricPath | undefined)[] };

  private slices(): GlassChartSlice[] {
    const { slices, restLabel } = this.viewModel;
    return restLabel === undefined ? slices.slice() : gatheredSlices(slices, SERIES_COLOR_COUNT, restLabel);
  }

  private get size(): number {
    return this.viewModel.size ?? DEFAULT_SIZE;
  }

  onViewModelUpdate(): void {
    const { reading } = this.state;
    if (reading !== undefined && reading >= this.slices().length) {
      this.state = { ...this.state, reading: undefined };
    }
  }

  private readAt(x: number, y: number): void {
    const half = this.size / 2;
    // From well inside the ring: it is narrower than a finger.
    this.read(this.sliceUnder(x, y, half * 0.45, half * 1.1));
  }

  /** The slice at `x`, `y` in the square of the ring, if that is between `inner` and `outer` from the middle. */
  private sliceUnder(x: number, y: number, inner: number, outer: number): number | undefined {
    const half = this.size / 2;
    return sliceAt(this.slices().map(({ value }) => value), x - half, y - half, inner, outer);
  }

  /** The ring is one element: which slice the pointer is on comes from where it is, and it is as exact as a slice looks. */
  private onRingHover = ({ hovered, x, y }: HoverEvent): void => {
    if (this.isDestroyed() || this.drag.dragging) {
      return;
    }
    const slice = hovered ? this.sliceUnder(x, y, this.size * (0.5 - THICKNESS), this.size / 2) : undefined;
    if (slice !== undefined) {
      this.read(slice);
    } else if (this.hoveredSlice !== undefined && this.state.reading === this.hoveredSlice) {
      // What the keys have read since stays read.
      this.read(undefined);
    }
    this.hoveredSlice = slice;
  };

  private read(reading: number | undefined): void {
    if (reading !== this.state.reading) {
      this.animate(GlassMotion.press, () => this.setState({ reading }));
    }
  }

  private onHover = (index: number, hovered: boolean): void => {
    if (hovered) {
      this.read(index);
    } else if (this.state.reading === index) {
      this.read(undefined);
    }
  };

  /** The path of each slice, or of the whole ring when there is nothing to divide it by. */
  private sectors(slices: readonly GlassChartSlice[], size: number): (GeometricPath | undefined)[] {
    const values = slices.map(({ value }) => value);
    const key = [size, ...values].join(' ');
    if (this.drawn?.key !== key) {
      const shown = values.filter(value => value > 0).length;
      const arcs = shown > 0 ? ringArcs(values) : [{ start: 0, sweep: Math.PI * 2 }];
      const gap = shown > 1 ? GAP : 0;
      this.drawn = {
        key,
        paths: arcs.map(arc =>
          arc.sweep > 0 ? outlined(ringSector(arc, size / 2, size * (0.5 - THICKNESS), gap), size) : undefined,
        ),
      };
    }
    return this.drawn.paths;
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  onRender(): void {
    const { accessibilityLabel, totalLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const format = this.viewModel.formatValue ?? chartNumber;
    const { reading } = this.state;
    const slices = this.slices();
    const { size } = this;
    const sum = slices.reduce((total, { value }) => total + Math.max(0, value), 0);
    const told = reading === undefined ? undefined : slices[reading];
    const rows = slices.map(({ name, value }) => ({
      name,
      value: format(value),
      share: sum > 0 ? `${Math.round((Math.max(0, value) / sum) * 100)}%` : '',
    }));
    const columns = donutColumns(rows, this.state.width - size - spacing.cardGap);
    const inside = size * (1 - THICKNESS * 2) - spacing.gap * 2;
    <view
      ref={this.keys}
      width="100%"
      height={donutChartHeight(slices.length, size)}
      onLayout={this.onLayout}
      flexDirection="row"
      alignItems="center"
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={
        told === undefined || reading === undefined ? `${totalLabel} ${format(sum)}` : `${told.name} ${rows[reading].value}, ${rows[reading].share}`
      }
    >
      <OpticalView
        width={size}
        height={size}
        // Around the ring is clockwise in every language.
        direction="ltr"
        justifyContent="center"
        alignItems="center"
        flexDirection="column"
        hoverMoves
        onHoverChange={this.onRingHover}
        {...this.drag.handlers}
      >
        {this.sectors(slices, size).forEach((path, index) => {
          if (path !== undefined) {
            <shape
              key={`slice${index}`}
              position="absolute"
              left={0}
              top={0}
              width={size}
              height={size}
              path={path}
              fillColor={sum > 0 ? chartColor(theme, index, slices[index].color) : theme.trackFill}
              opacity={reading === undefined || reading === index ? 1 : BESIDE}
            />;
          }
        })}
        <label {...type.headline} value={format(told?.value ?? sum)} color={theme.primaryText} width={inside} textAlign="center" numberOfLines={1} touchEnabled={false} />
        <label {...type.caption} value={told === undefined || reading === undefined ? totalLabel : `${told.name} ${rows[reading].share}`} color={theme.secondaryText} width={inside} textAlign="center" numberOfLines={1} touchEnabled={false} />
      </OpticalView>
      <layout flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} marginLeft={spacing.cardGap}>
        {rows.forEach(({ name, value, share }, index) => {
          <GlassDonutRow
            key={`row${index}`}
            index={index}
            name={name}
            value={columns.value ? value : undefined}
            share={columns.share ? share : undefined}
            color={chartColor(theme, index, slices[index].color)}
            read={reading === index}
            theme={theme}
            onHover={this.onHover}
          />;
        })}
      </layout>
    </view>;
  }
}

interface GlassDonutRowViewModel {
  index: number;
  name: string;
  value?: string;
  share?: string;
  color: string;
  read: boolean;
  theme: GlassTheme;
  onHover: (index: number, hovered: boolean) => void;
}

/** A slice in the legend. */
class GlassDonutRow extends Component<GlassDonutRowViewModel> {
  private onHoverChange = (event: HoverEvent): void => {
    if (!this.isDestroyed()) {
      this.viewModel.onHover(this.viewModel.index, event.hovered);
    }
  };

  onRender(): void {
    const { name, value, share, color, read, theme } = this.viewModel;
    <view
      height={ROW_HEIGHT}
      borderRadius={radius.well}
      backgroundColor={read ? theme.hoverWash : 'rgba(0,0,0,0)'}
      paddingLeft={ROW_PADDING}
      paddingRight={ROW_PADDING}
      flexDirection="row"
      alignItems="center"
      onHoverChange={this.onHoverChange}
    >
      <view width={LEGEND_MARK} height={LEGEND_MARK} borderRadius={pillRadius(LEGEND_MARK)} backgroundColor={color} marginRight={spacing.gap} />
      <label {...type.label} value={name} color={theme.primaryText} numberOfLines={1} flexGrow={1} flexShrink={1} flexBasis={0} />
      {value !== undefined ? <label key="value" {...type.labelStrong} value={value} color={theme.primaryText} marginLeft={spacing.gap} /> : undefined}
      {share !== undefined ? (
        <label key="share" {...type.label} value={share} color={theme.secondaryText} width={SHARE_WIDTH} textAlign="right" />
      ) : undefined}
    </view>;
  }
}
