import { GlassChartScale, GlassChartSeries, GlassPoint, chartColor, chartExtent, chartScale, knownRuns } from './GlassChart';
import { GlassChartLine } from './GlassChartLine';
import { pillRadius } from './GlassMetrics';
import { GlassPlot, GlassPlotArea, GlassPlotViewModel } from './GlassPlot';
import { GlassTheme } from './GlassTheme';

/** The mark on a line at the place being read, and the ring around it. */
const MARKER = 12;
const MARKER_RING = 2;

export interface GlassLineChartViewModel extends GlassPlotViewModel {
  /** Draws a curve from point to point, which passes no value that is not between the two. Defaults to true. */
  smooth?: boolean;
  /** Fills the space under each line, for amounts. The axis then reaches zero. Defaults to false. */
  area?: boolean;
  /** Has the axis reach zero. Defaults to false for lines, which are read by their slope, and is always so with `area`. */
  fromZero?: boolean;
}

/**
 * How one or a few measures change along something that goes on: days, distance. Fills the width
 * of its parent. Moving a pointer or a finger along it, or the arrow keys, reads one place, which
 * the legend tells. An undefined value is a gap in its line.
 *
 *     <GlassLineChart labels={DAYS} series={[{ name: 'Visits', values: visits }]} accessibilityLabel="Visits by day" />
 */
export class GlassLineChart extends GlassPlot<GlassLineChartViewModel> {
  /** The points of each line, kept while nothing they are made of changes, so that reading a place builds no path anew. */
  private lines: GlassPoint[][][] = [];
  private madeOf?: { series: readonly GlassChartSeries[]; width: number; height: number; min: number; max: number };

  protected scale(): GlassChartScale {
    const { least, greatest } = chartExtent(this.viewModel.series);
    return chartScale(least, greatest, this.viewModel.area === true || this.viewModel.fromZero === true);
  }

  private linesIn(area: GlassPlotArea): GlassPoint[][][] {
    const { series } = this.viewModel;
    const { width, height, scale } = area;
    const before = this.madeOf;
    if (
      before?.series !== series ||
      before.width !== width ||
      before.height !== height ||
      before.min !== scale.min ||
      before.max !== scale.max
    ) {
      this.madeOf = { series, width, height, min: scale.min, max: scale.max };
      this.lines = series.map(({ values }) =>
        knownRuns(values).map(run => run.map(({ place, value }) => ({ x: area.x(place), y: area.y(value) }))),
      );
    }
    return this.lines;
  }

  protected renderMarks(area: GlassPlotArea, theme: GlassTheme, reading: number | undefined): void {
    const { series, smooth } = this.viewModel;
    const baseline = this.viewModel.area ? area.y(0) : undefined;
    if (reading !== undefined) {
      <view
        key="crosshair"
        position="absolute"
        left={area.x(reading) - 0.5}
        top={0}
        width={1}
        height={area.height}
        backgroundColor={theme.secondaryText}
        opacity={0.5}
        touchEnabled={false}
      />;
    }
    this.linesIn(area).forEach((runs, index) => {
      const color = chartColor(theme, index, series[index].color);
      runs.forEach((points, run) => {
        if (points.length > 1) {
          <GlassChartLine key={`line${index}-${run}`} points={points} color={color} smooth={smooth !== false} baseline={baseline} />;
        } else {
          // A value alone between two gaps has no line to be seen by.
          this.renderMarker(`alone${index}-${run}`, points[0], color, theme);
        }
      });
    });
    if (reading !== undefined) {
      series.forEach(({ values, color }, index) => {
        const value = values[reading];
        if (value !== undefined) {
          this.renderMarker(`marker${index}`, { x: area.x(reading), y: area.y(value) }, chartColor(theme, index, color), theme);
        }
      });
    }
  }

  private renderMarker(key: string, { x, y }: GlassPoint, color: string, theme: GlassTheme): void {
    <view
      key={key}
      position="absolute"
      left={x - MARKER / 2}
      top={y - MARKER / 2}
      width={MARKER}
      height={MARKER}
      borderRadius={pillRadius(MARKER)}
      backgroundColor={color}
      borderWidth={MARKER_RING}
      borderColor={theme.thumbFill}
      touchEnabled={false}
    />;
  }
}
