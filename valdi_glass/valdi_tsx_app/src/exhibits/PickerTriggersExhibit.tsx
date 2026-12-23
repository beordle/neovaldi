import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { PullMenuSource } from '../stores/PullMenuStore';
import { ExhibitCard } from './ExhibitCard';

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
    <view flexDirection="row" height={66}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={66}
        marginRight={10}
        borderRadius={20}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenDatePicker}
      >
        <label value="DatePicker · 日历" font={systemBoldFont(13)} color={primaryText} height={18} />
        <layout flexDirection="row" alignItems="center" height={15}>
          <label value={`2026年12月${selectedDay}日`} font={systemFont(11)} color={theme.accentText} height={15} />
          <GlassIcon name="chevronDown" size={11} color={theme.accentText} marginLeft={2} />
        </layout>
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={66}
        borderRadius={20}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenPullMenu}
      >
        <label value="Menu · 下拉菜单" font={systemBoldFont(13)} color={primaryText} height={18} />
        <layout flexDirection="row" alignItems="center" height={15}>
          <label value={menuChoice} font={systemFont(11)} color={secondaryText} height={15} />
          <GlassIcon name="chevronDown" size={11} color={secondaryText} marginLeft={2} />
        </layout>
        {badgeCount > 0 ? (
          <view
            position="absolute"
            right={10}
            top={10}
            width={22}
            height={22}
            borderRadius={11}
            backgroundColor={theme.destructive}
            justifyContent="center"
            alignItems="center"
          >
            <label value={`${badgeCount}`} font={systemBoldFont(11)} textAlign="center" color={theme.onStatus} width={18} height={14} />
          </view>
        ) : undefined}
      </ExhibitCard>
    </view>;
  }
}
