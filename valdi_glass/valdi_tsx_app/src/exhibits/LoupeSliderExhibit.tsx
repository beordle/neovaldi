import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassLoupeSlider } from 'glass_kit/src/GlassLoupeSlider';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { LoupeSource } from '../stores/LoupeStore';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

/**
 * Slider whose thumb swells into a clear magnifying droplet while held. Its position is the loupe
 * store's, so it outlives the page and "reset all optics" can return it to its default.
 */
export class LoupeSliderExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly loupeSource = new LoupeSource(this);

  private onLoupeChange = (value: number): void => {
    this.loupeSource.store?.set(value);
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const loupePos = this.loupeSource.resolve();
    <ExhibitCard
      material="stage"
      width="100%"
      height={146}
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={22} marginBottom={4}>
        <label {...type.title} value="SwiftUI.Slider · 放大镜水滴滑块" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <label {...type.title} value={`${Math.round(loupePos * 100)}%`} textAlign="right" color={theme.accentText} width={60} />
      </view>
      <label {...type.caption} value="按住滑块左右拖动，拇指瞬间膨胀为透明折射水滴" color={secondaryText} marginBottom={18} />
      <GlassLoupeSlider
        value={loupePos}
        onChange={this.onLoupeChange}
        tickCount={5}
        accessibilityLabel="放大镜水滴滑块"
      />
    </ExhibitCard>;
  }
}
