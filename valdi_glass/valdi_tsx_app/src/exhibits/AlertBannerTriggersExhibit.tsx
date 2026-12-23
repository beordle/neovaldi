import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ExhibitCard } from './ExhibitCard';

export interface AlertBannerTriggersViewModel {
  bannerOpen: boolean;
  onOpenAlert: () => void;
  onToggleBanner: () => void;
}

/** Two cards: one opens the alert dialog, one drops and lifts the notification banner and carries the accent while it is down. */
export class AlertBannerTriggersExhibit extends Component<AlertBannerTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { bannerOpen } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const bannerText = bannerOpen ? theme.onAccent : primaryText;
    <view flexDirection="row" height={68} marginBottom={10}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={10}
        borderRadius={20}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenAlert}
      >
        <label value="液态弹窗 Alert" font={systemBoldFont(13)} color={primaryText} height={18} />
        <label value="SwiftUI .alert 模态" font={systemFont(10)} color={secondaryText} height={14} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        borderRadius={20}
        glassTint={bannerOpen ? theme.accentTint : undefined}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onToggleBanner}
      >
        <label value="顶部灵动横幅" font={systemBoldFont(13)} color={bannerText} height={18} />
        <label value={bannerOpen ? '点击收起通知' : 'Dynamic Banner'} font={systemFont(10)} color={bannerOpen ? theme.onAccent : secondaryText} height={14} />
      </ExhibitCard>
    </view>;
  }
}
