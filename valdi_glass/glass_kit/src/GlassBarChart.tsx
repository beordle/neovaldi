import { GlassChartScale, chartColor, chartExtent, chartScale, stackAt, stackExtent } from './GlassChart';
import { GlassPlot, GlassPlotArea, GlassPlotViewModel } from './GlassPlot';
import { GlassTheme } from './GlassTheme';

/** The widest a bar is, however few there are. */
const MAX_BAR = 24;
/** The narrowest, however many. */
const MIN_BAR = 1;
/** How much of its place a bar, or a group of them, takes. */
const SHARE = 0.68;
/** Between two bars of a group and between two pieces of a stack: the card shows through. */
const GAP = 2;
/** How round the end of a bar is that says how much it stands for. The end at zero is square. */
const END_RADIUS = 4;

export interface GlassBarChartViewModel extends GlassPlotViewModel {
  /** Stands the series on each other, for the parts of a sum, instead of beside each other. Defaults to false. */
  stacked?: boolean;
}

/**
 * One or a few measures of a number of things that are apart: months, cities. Fills the width of
 * its parent. Its axis always reaches zero, negative values hang below it, and a place is read
 * as in a `GlassLineChart`.
 */
export class GlassBarChart extends GlassPlot<GlassBarChartViewModel> {
  protected scale(): GlassChartScale {
    const { series, labels, stacked } = this.viewModel;
    const { least, greatest } = stacked ? stackExtent(series, labels.length) : chartExtent(series);
    return chartScale(least, greatest, true);
  }

  protected renderMarks(area: GlassPlotArea, theme: GlassTheme, reading: number | undefined): void {
    const { series, labels, stacked } = this.viewModel;
    if (reading !== undefined) {
      this.renderBand(area, theme, reading);
    }
    const abreast = stacked ? 1 : Math.max(1, series.length);
    const gap = area.slot * SHARE > abreast * (GAP + MIN_BAR) * 2 ? GAP : 0;
    const width = Math.max(MIN_BAR, Math.min(MAX_BAR, (area.slot * SHARE - gap * (abreast - 1)) / abreast));
    const group = width * abreast + gap * (abreast - 1);
    labels.forEach((_, place) => {
      const left = area.x(place) - group / 2;
      const pieces = stacked ? stackAt(series, place) : undefined;
      series.forEach(({ values, color }, index) => {
        const value = values[place];
        if (value === undefined || value === 0) {
          return;
        }
        const { from, to, outermost } = pieces?.[index] ?? { from: 0, to: value, outermost: true };
        this.renderBar(
          `bar${place}-${index}`,
          stacked ? left : left + index * (width + gap),
          width,
          area.y(from),
          area.y(to),
          outermost,
          // A piece that stands on another leaves the gap between them.
          from === 0 ? 0 : GAP,
          chartColor(theme, index, color),
        );
      });
    });
  }

  private renderBar(key: string, left: number, width: number, start: number, end: number, outermost: boolean, gap: number, color: string): void {
    const up = end <= start;
    // Something is always to be seen of a value that is not zero.
    const height = Math.max(1, Math.abs(end - start) - gap);
    const round = outermost ? Math.min(END_RADIUS, width / 2, height) : 0;
    <view
      key={key}
      position="absolute"
      left={left}
      top={up ? start - gap - height : start + gap}
      width={width}
      height={height}
      borderRadius={up ? `${round} ${round} 0 0` : `0 0 ${round} ${round}`}
      backgroundColor={color}
      touchEnabled={false}
    />;
  }
}
