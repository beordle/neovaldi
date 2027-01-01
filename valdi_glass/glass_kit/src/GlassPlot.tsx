import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { HoverEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassChartScale, GlassChartSeries, chartColor, chartNumber, movedPlace, placeAt, shownLabels, textRoom } from './GlassChart';
import { LEGEND_MARK, LEGEND_ROW, legendPlaces } from './GlassChartLegend';
import { DragGesture } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { valueMoveOf } from './GlassValueKeys';

const { radius, spacing, type } = GLASS_METRICS;
const AXIS_SIZE = GLASS_METRICS.base.typeSize - 2;
const AXIS_ROW = type.caption.height;
const HAIRLINE = 1;
/** The least height of a chart without an explicit one: 50 units. */
const DEFAULT_HEIGHT = GLASS_METRICS.space(50);

/** What the charts that have a value axis take. */
export interface GlassPlotViewModel {
  /** What each place along the chart is: a day, a city. One for each value of a series. */
  labels: readonly string[];
  /** What is measured. Up to six have a colour of their own; give another array when a value changes. */
  series: readonly GlassChartSeries[];
  /** What a screen reader says the chart shows. Its value is the place being read. */
  accessibilityLabel: string;
  /** Height in points of the whole chart, legend and labels included. Defaults to 200. */
  height?: number;
  /** Writes a value, on the axis and in the legend. Defaults to `1,284`, `12.9K`, `4.2M`. */
  formatValue?: (value: number) => string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassPlotState {
  width: number;
  /** The place being read: under the pointer or the finger, or where the arrow keys took it. None: the last is told. */
  reading?: number;
}

/** What the marks of a chart are drawn by, in points from the top left of the plot. */
export interface GlassPlotArea {
  width: number;
  height: number;
  /** How wide each place is. */
  slot: number;
  scale: GlassChartScale;
  /** Where `value` is, from the top. */
  y(value: number): number;
  /** Where the middle of `place` is, from the left. */
  x(place: number): number;
}

/**
 * Base of the charts with a value axis: everything but the marks. The legend over the plot is
 * also the readout, so that a value is read in the same place whichever mark is under the
 * pointer, and no finger covers it. A subclass says how far the axis runs and draws the marks.
 */
export abstract class GlassPlot<ViewModel extends GlassPlotViewModel> extends StatefulComponent<ViewModel, GlassPlotState> {
  state: GlassPlotState = { width: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keys = new GlassFocusKeys(press => {
    const move = valueMoveOf(press);
    const { length } = this.viewModel.labels;
    if (move === undefined || length === 0) {
      return false;
    }
    this.read(movedPlace(this.state.reading, move, length));
    return true;
  });

  /** What was read before the finger landed, which a scroll that takes the touch brings back. */
  private readingBefore?: number;
  private readonly drag = new DragGesture(this, {
    axis: 'horizontal',
    onPress: pressed => {
      if (pressed) {
        this.readingBefore = this.state.reading;
      }
    },
    onBegin: ({ x }) => this.readAt(x),
    onMove: ({ x }) => this.readAt(x),
    // What was read stays read: the finger no longer covers it.
    onEnd: () => {},
    onCancel: () => this.read(this.readingBefore),
  });

  /** The values the axis has to hold. */
  protected abstract scale(): GlassChartScale;
  /** Draws what lies under the marks at the place being read, and the marks. */
  protected abstract renderMarks(area: GlassPlotArea, theme: GlassTheme, reading: number | undefined): void;

  protected format(value: number): string {
    return (this.viewModel.formatValue ?? chartNumber)(value);
  }

  onViewModelUpdate(): void {
    const { reading } = this.state;
    if (reading !== undefined && reading >= this.viewModel.labels.length) {
      this.state = { ...this.state, reading: undefined };
    }
  }

  private plotWidth = 0;

  private readAt(x: number): void {
    this.read(placeAt(x, this.plotWidth, this.viewModel.labels.length));
  }

  private read(reading: number | undefined): void {
    if (reading !== this.state.reading) {
      this.setState({ reading });
    }
  }

  private onHover = (place: number, hovered: boolean): void => {
    if (hovered) {
      this.read(place);
    } else if (this.state.reading === place && !this.drag.dragging) {
      this.read(undefined);
    }
  };

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  private valueText(series: GlassChartSeries, place: number): string {
    const value = series.values[place];
    return value === undefined ? '–' : this.format(value);
  }

  onRender(): void {
    const { labels, series, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { width, reading } = this.state;
    const told = labels.length === 0 ? undefined : reading ?? labels.length - 1;
    <view
      ref={this.keys}
      width="100%"
      height={this.viewModel.height ?? DEFAULT_HEIGHT}
      // Time and numbers run from left to right in every language a chart is read in.
      direction="ltr"
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={
        told === undefined ? undefined : [labels[told], ...series.map(each => `${each.name} ${this.valueText(each, told)}`)].join(', ')
      }
      onLayout={this.onLayout}
    >
      {width > 0 && told !== undefined ? this.renderChart(width, told, theme) : undefined}
    </view>;
  }

  private renderChart(width: number, told: number, theme: GlassTheme): void {
    const { labels, series } = this.viewModel;
    const { reading } = this.state;
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;
    const legend = legendPlaces(
      series.map(each => ({
        name: each.name,
        widest: labels.map((_, place) => this.valueText(each, place)).reduce((a, b) => (textRoom(b, 1000) > textRoom(a, 1000) ? b : a), ''),
      })),
      width,
    );
    const head = LEGEND_ROW * (legend.rows + 1) + spacing.gap;
    const scale = this.scale();
    const ticks = scale.ticks.map(value => ({ value, text: this.format(value) }));
    const axisWidth = Math.max(...ticks.map(({ text }) => textRoom(text, AXIS_SIZE))) + spacing.gap;
    const plotWidth = Math.max(0, width - axisWidth);
    const plotHeight = Math.max(0, height - head - AXIS_ROW - spacing.rowGap);
    this.plotWidth = plotWidth;
    const slot = plotWidth / labels.length;
    const area: GlassPlotArea = {
      width: plotWidth,
      height: plotHeight,
      slot,
      scale,
      y: value => ((scale.max - value) / (scale.max - scale.min)) * plotHeight,
      x: place => (place + 0.5) * slot,
    };

    <label key="place" {...type.label} position="absolute" left={0} top={0} width={width} value={labels[told]} color={theme.secondaryText} numberOfLines={1} />;
    series.forEach((each, index) => {
      const place = legend.places[index];
      <layout
        key={`legend${index}`}
        position="absolute"
        left={place.left}
        top={LEGEND_ROW * (place.row + 1)}
        width={place.width}
        height={LEGEND_ROW}
        flexDirection="row"
        alignItems="center"
      >
        <view
          width={LEGEND_MARK}
          height={LEGEND_MARK}
          borderRadius={pillRadius(LEGEND_MARK)}
          backgroundColor={chartColor(theme, index, each.color)}
          marginRight={spacing.rowGap}
        />
        <label {...type.label} value={each.name} color={theme.secondaryText} numberOfLines={1} flexShrink={1} marginRight={spacing.rowGap} />
        <label {...type.labelStrong} value={this.valueText(each, told)} color={theme.primaryText} numberOfLines={1} />
      </layout>;
    });

    <view key="plot" position="absolute" left={0} top={head} width={plotWidth} height={plotHeight + AXIS_ROW} {...this.drag.handlers}>
      {ticks.forEach(({ value }, index) => {
        <view
          key={`grid${index}`}
          position="absolute"
          left={0}
          top={area.y(value) - HAIRLINE / 2}
          width={plotWidth}
          height={HAIRLINE}
          backgroundColor={theme.separator}
          touchEnabled={false}
        />;
      })}
      <layout key="marks" position="absolute" left={0} top={0} width={plotWidth} height={plotHeight}>
        {this.renderMarks(area, theme, reading)}
      </layout>
      {/* Over the marks, and larger than any: a whole place answers the pointer, not the mark alone. */}
      {labels.forEach((_, place) => {
        <GlassPlotPlace key={`hover${place}`} place={place} left={place * slot} width={slot} height={plotHeight + AXIS_ROW} onHover={this.onHover} />;
      })}
    </view>;

    ticks.forEach(({ value, text }, index) => {
      <label
        key={`tick${index}`}
        {...type.caption}
        position="absolute"
        left={plotWidth}
        top={head + area.y(value) - AXIS_ROW / 2}
        width={axisWidth}
        value={text}
        textAlign="right"
        color={theme.secondaryText}
      />;
    });

    const room = Math.max(...labels.map(text => textRoom(text, AXIS_SIZE)));
    shownLabels(labels.length, room, slot).forEach(place => {
      const wide = Math.min(room, width);
      <label
        key={`label${place}`}
        {...type.caption}
        position="absolute"
        left={Math.max(0, Math.min(width - wide, area.x(place) - wide / 2))}
        top={head + plotHeight + spacing.rowGap}
        width={wide}
        value={labels[place]}
        textAlign="center"
        color={place === reading ? theme.primaryText : theme.secondaryText}
        touchEnabled={false}
      />;
    });
  }

  /** The wash behind the place being read. */
  protected renderBand(area: GlassPlotArea, theme: GlassTheme, place: number): void {
    <view
      key="band"
      position="absolute"
      left={place * area.slot}
      top={0}
      width={area.slot}
      height={area.height}
      borderRadius={radius.well}
      backgroundColor={theme.hoverWash}
      touchEnabled={false}
    />;
  }
}

interface GlassPlotPlaceViewModel {
  place: number;
  left: number;
  width: number;
  height: number;
  onHover: (place: number, hovered: boolean) => void;
}

/** The part of the plot a place answers the pointer in. */
class GlassPlotPlace extends Component<GlassPlotPlaceViewModel> {
  private onHoverChange = (event: HoverEvent): void => {
    if (!this.isDestroyed()) {
      this.viewModel.onHover(this.viewModel.place, event.hovered);
    }
  };

  onRender(): void {
    const { left, width, height } = this.viewModel;
    <view position="absolute" left={left} top={0} width={width} height={height} onHoverChange={this.onHoverChange} />;
  }
}
