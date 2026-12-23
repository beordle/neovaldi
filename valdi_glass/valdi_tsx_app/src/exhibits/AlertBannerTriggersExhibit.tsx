import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface AlertBannerTriggersViewModel {
  t: ThemeTokens;
  bannerOpen: boolean;
  onOpenAlert: () => void;
  onToggleBanner: () => void;
}

/** Two cards: one opens the alert dialog, one drops and lifts the notification banner. */
export class AlertBannerTriggersExhibit extends Component<AlertBannerTriggersViewModel> {
  onRender(): void {
    const { t, bannerOpen } = this.viewModel;
    const { primaryText, subText, cardTint, activeMaterial, cardBlur } = t;
    <view flexDirection="row" height={68} marginBottom={10}>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={10}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint={withAlpha(t.theme.accent, 0.44)}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenAlert}
      >
        <label value="液态弹窗 Alert" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
        <label value="SwiftUI .alert 模态" font={systemFont(10)} color="rgba(255,255,255,0.85)" height={14} />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint={bannerOpen ? 'rgba(48,209,88,0.44)' : cardTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onToggleBanner}
      >
        <label value="顶部灵动横幅" font={systemBoldFont(13)} color={primaryText} height={18} />
        <label value={bannerOpen ? '点击收起通知' : 'Dynamic Banner'} font={systemFont(10)} color={subText} height={14} />
      </LiquidGlass>
    </view>;
  }
}
