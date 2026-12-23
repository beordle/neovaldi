import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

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
    const bannerText = bannerOpen ? theme.onAccentTint : primaryText;
    <view flexDirection="row" height={height.tile} marginBottom={spacing.cardGap}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        marginRight={spacing.gap}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenAlert}
      >
        <label {...type.title} value="液态弹窗 Alert" color={primaryText} />
        <label {...type.caption} value="SwiftUI .alert 模态" color={secondaryText} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        glassTint={bannerOpen ? theme.accentTint : undefined}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onToggleBanner}
      >
        <label {...type.title} value="顶部灵动横幅" color={bannerText} />
        <label {...type.caption} value={bannerOpen ? '点击收起通知' : 'Dynamic Banner'} color={bannerOpen ? theme.onAccentTint : secondaryText} />
      </ExhibitCard>
    </view>;
  }
}
