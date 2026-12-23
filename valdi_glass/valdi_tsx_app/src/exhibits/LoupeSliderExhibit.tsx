import { GlassLoupeSlider } from 'glass_kit/src/GlassLoupeSlider';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { LoupeSource } from '../stores/LoupeStore';
import { ExhibitCard } from './ExhibitCard';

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
      marginBottom={14}
      borderRadius={26}
      flexDirection="column"
      padding={16}
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={22} marginBottom={4}>
        <label value="SwiftUI.Slider · 放大镜水滴滑块" font={systemBoldFont(14)} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} height={20} />
        <label value={`${Math.round(loupePos * 100)}%`} font={systemBoldFont(14)} textAlign="right" color={theme.accentText} width={60} height={20} />
      </view>
      <label value="按住滑块左右拖动，拇指瞬间膨胀为透明折射水滴" font={systemFont(11)} color={secondaryText} height={16} marginBottom={18} />
      <GlassLoupeSlider
        value={loupePos}
        onChange={this.onLoupeChange}
        tickCount={5}
        accessibilityLabel="放大镜水滴滑块"
      />
    </ExhibitCard>;
  }
}
