import { GlassLoupeSlider } from 'glass_kit/src/GlassLoupeSlider';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const DEFAULT_LOUPE_POS = 0.62;

export interface LoupeSliderViewModel extends ExhibitViewModel {
  /** Changes when the visitor resets all optics; the slider then returns to its default. */
  resetCount: number;
}

interface LoupeSliderState {
  loupePos: number;   // 0..1
  resetCount: number; // the reset this position was last brought in line with
}

/** Slider whose thumb swells into a clear magnifying droplet while held. */
export class LoupeSliderExhibit extends Exhibit<LoupeSliderViewModel, LoupeSliderState> {
  state: LoupeSliderState = { loupePos: DEFAULT_LOUPE_POS, resetCount: this.viewModel.resetCount };

  protected memoryKey(): string {
    return 'loupeSlider';
  }

  onViewModelUpdate(): void {
    // Covers a reset while on screen and one that happened while the page was away. Assigned
    // directly because a render always follows a view model update; the reset animates because
    // its sender changes the count inside an animation.
    if (this.state.resetCount !== this.viewModel.resetCount) {
      this.state = { loupePos: DEFAULT_LOUPE_POS, resetCount: this.viewModel.resetCount };
    }
  }

  private onLoupeChange = (value: number): void => {
    this.setState({ loupePos: value });
  };

  onRender(): void {
    const { theme, primaryText, subText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    <LiquidGlass
      {...GlassMaterials.stage}
      width="100%"
      height={146}
      marginBottom={14}
      borderRadius={26}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={16}
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={22} marginBottom={4}>
        <label value="SwiftUI.Slider · 放大镜水滴滑块" font={systemBoldFont(14)} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} height={20} />
        <label value={`${Math.round(this.state.loupePos * 100)}%`} font={systemBoldFont(14)} textAlign="right" color={theme.accent} width={60} height={20} />
      </view>
      <label value="按住滑块左右拖动，拇指瞬间膨胀为透明折射水滴" font={systemFont(11)} color={subText} height={16} marginBottom={18} />
      <GlassLoupeSlider
        value={this.state.loupePos}
        onChange={this.onLoupeChange}
        tickCount={5}
        accessibilityLabel="放大镜水滴滑块"
      />
    </LiquidGlass>;
  }
}
