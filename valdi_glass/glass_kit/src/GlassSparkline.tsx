import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassPoint, chartExtent, knownRuns } from './GlassChart';
import { CHART_LINE_WIDTH, GlassChartLine } from './GlassChartLine';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_HEIGHT = GLASS_METRICS.height.well;
const END = 6;

export interface GlassSparklineViewModel {
  /** From the first to the last; undefined is a gap. Give another array when a value changes. */
  values: readonly (number | undefined)[];
  /** Defaults to the theme's accent. */
  color?: string;
  /** Height in points. Defaults to 28. */
  height?: number;
  /** Fills the space under the line. Defaults to false. */
  area?: boolean;
  /** What a screen reader says. Leave it out where the text beside the line says it already. */
  accessibilityLabel?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassSparklineState {
  width: number;
}

/**
 * The shape of a measure beside its number, in the space of a line of text: no axis, no values,
 * a dot on the last one. As wide as its parent, and from its least value to its greatest high.
 * It takes no touch; for something to be read, use a `GlassLineChart`.
 */
export class GlassSparkline extends StatefulComponent<GlassSparklineViewModel, GlassSparklineState> {
  state: GlassSparklineState = { width: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  /** Kept while nothing it is made of changes, so that a render for another reason builds no path anew. */
  private runs: GlassPoint[][] = [];
  private madeOf?: { values: readonly (number | undefined)[]; width: number; height: number };

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  private runsIn(width: number, height: number): GlassPoint[][] {
    const { values } = this.viewModel;
    if (this.madeOf?.values !== values || this.madeOf.width !== width || this.madeOf.height !== height) {
      this.madeOf = { values, width, height };
      const { least, greatest } = chartExtent([{ name: '', values }]);
      const inset = END / 2 + 1;
      const step = values.length > 1 ? (width - inset * 2) / (values.length - 1) : 0;
      this.runs = knownRuns(values).map(run =>
        run.map(({ place, value }) => ({
          x: inset + place * step,
          // A measure that never changes runs along the middle.
          y: greatest === least ? height / 2 : inset + ((greatest - value) / (greatest - least)) * (height - inset * 2),
        })),
      );
    }
    return this.runs;
  }

  onRender(): void {
    const { accessibilityLabel, area } = this.viewModel;
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;
    const { width } = this.state;
    const color = this.viewModel.color ?? this.themeSource.resolve(this.viewModel.theme).accent;
    const runs = width > 0 ? this.runsIn(width, height) : [];
    const last = runs[runs.length - 1]?.slice(-1)[0];
    <view
      width="100%"
      height={height}
      direction="ltr"
      touchEnabled={false}
      accessibilityLabel={accessibilityLabel}
      accessibilityCategory={accessibilityLabel === undefined ? undefined : 'image'}
      onLayout={this.onLayout}
    >
      {runs.forEach((points, index) => {
        <GlassChartLine key={`line${index}`} points={points} color={color} smooth={true} baseline={area ? height - CHART_LINE_WIDTH : undefined} />;
      })}
      {last !== undefined ? (
        <view key="end" position="absolute" left={last.x - END / 2} top={last.y - END / 2} width={END} height={END} borderRadius={pillRadius(END)} backgroundColor={color} />
      ) : undefined}
    </view>;
  }
}
