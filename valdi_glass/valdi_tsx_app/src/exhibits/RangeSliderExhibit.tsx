import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassRangeSlider } from 'glass_kit/src/GlassRangeSlider';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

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
    const { theme, primaryText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    <LiquidGlass
      {...GlassMaterials.card}
      width="100%"
      height={82}
      marginTop={10}
      borderRadius={24}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={18} marginBottom={10}>
        <label value="Range Slider · 双滑块区间" font={systemBoldFont(13)} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} height={18} />
        <label
          value={`¥${Math.round(rangeMin * 1000)} — ¥${Math.round(rangeMax * 1000)}`}
          font={systemBoldFont(13)}
          textAlign="right"
          color={theme.accent}
          width={120}
          height={18}
        />
      </view>
      <GlassRangeSlider
        lower={rangeMin}
        upper={rangeMax}
        onChange={this.onRangeChange}
        accessibilityLabel="价格区间"
      />
    </LiquidGlass>;
  }
}
