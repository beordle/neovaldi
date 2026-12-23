import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { PullMenuSource } from '../stores/PullMenuStore';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

export interface PickerTriggersViewModel {
  onOpenDatePicker: () => void;
  onOpenPullMenu: () => void;
}

/** Two cards opening the calendar and the pull-down menu; each shows the overlay's current choice. */
export class PickerTriggersExhibit extends Component<PickerTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly dateSource = new DateSelectionSource(this);
  private readonly pullMenuSource = new PullMenuSource(this);

  onRender(): void {
    const selectedDay = this.dateSource.resolve();
    const { choice: menuChoice, badgeCount } = this.pullMenuSource.resolve();
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    <view flexDirection="row" height={height.tile}>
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
        onTap={this.viewModel.onOpenDatePicker}
      >
        <label {...type.title} value="DatePicker · 日历" color={primaryText} />
        <layout flexDirection="row" alignItems="center" height={type.caption.height}>
          <label {...type.caption} value={`2026年12月${selectedDay}日`} color={theme.accentText} />
          <GlassIcon name="chevronDown" size={11} color={theme.accentText} marginLeft={2} />
        </layout>
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenPullMenu}
      >
        <label {...type.title} value="Menu · 下拉菜单" color={primaryText} />
        <layout flexDirection="row" alignItems="center" height={type.caption.height}>
          <label {...type.caption} value={menuChoice} color={secondaryText} />
          <GlassIcon name="chevronDown" size={11} color={secondaryText} marginLeft={2} />
        </layout>
        {badgeCount > 0 ? (
          <view
            position="absolute"
            right={spacing.tilePadding}
            top={spacing.tilePadding}
            width={22}
            height={22}
            borderRadius={11}
            backgroundColor={theme.destructive}
            justifyContent="center"
            alignItems="center"
          >
            <label {...type.captionStrong} value={`${badgeCount}`} textAlign="center" color={theme.onDestructive} width={18} />
          </view>
        ) : undefined}
      </ExhibitCard>
    </view>;
  }
}
