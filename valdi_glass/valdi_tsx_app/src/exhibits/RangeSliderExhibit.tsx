import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassRangeSlider } from 'glass_kit/src/GlassRangeSlider';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

interface RangeSliderState {
  rangeMin: number; // 0..1
  rangeMax: number; // 0..1
}

/** Two-thumb range slider picking a price interval. */
export class RangeSliderExhibit extends Exhibit<ExhibitViewModel, RangeSliderState> {
  state: RangeSliderState = { rangeMin: 0.22, rangeMax: 0.78 };

  protected memoryKey(): string {
    return 'rangeSlider';
  }

  private onRangeChange = (lower: number, upper: number): void => {
    this.setState({ rangeMin: lower, rangeMax: upper });
  };

  onRender(): void {
    const { rangeMin, rangeMax } = this.state;
    const theme = this.themeSource.resolve();
    const { primaryText } = theme;
    <ExhibitCard
      material="card"
      width="100%"
      height={82}
      marginTop={spacing.cardGap}
      flexDirection="column"
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={type.title.height} marginBottom={spacing.gap}>
        <label {...type.title} value="Range Slider · 双滑块区间" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <label
          {...type.title}
          value={`¥${Math.round(rangeMin * 1000)} — ¥${Math.round(rangeMax * 1000)}`}
          textAlign="right"
          color={theme.accentText}
          width={120}
        />
      </view>
      <GlassRangeSlider
        lower={rangeMin}
        upper={rangeMax}
        onChange={this.onRangeChange}
        accessibilityLabel="价格区间"
      />
    </ExhibitCard>;
  }
}
