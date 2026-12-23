import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface PickerTriggersViewModel {
  t: ThemeTokens;
  selectedDay: number;
  menuChoice: string;
  badgeCount: number;
  onOpenDatePicker: () => void;
  onOpenPullMenu: () => void;
}

/** Two cards opening the calendar and the pull-down menu; each shows the overlay's current choice. */
export class PickerTriggersExhibit extends Component<PickerTriggersViewModel> {
  onRender(): void {
    const { t, selectedDay, menuChoice, badgeCount } = this.viewModel;
    const { primaryText, subText, cardTint, activeMaterial, cardBlur } = t;
    <view flexDirection="row" height={66}>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={66}
        marginRight={10}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint={cardTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenDatePicker}
      >
        <label value="DatePicker · 日历" font={systemBoldFont(13)} color={primaryText} height={18} />
        <layout flexDirection="row" alignItems="center" height={15}>
          <label value={`2026年12月${selectedDay}日`} font={systemFont(11)} color={t.theme.accent} height={15} />
          <GlassIcon name="chevronDown" size={11} color={t.theme.accent} marginLeft={2} />
        </layout>
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={66}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint={cardTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={12}
        onTap={this.viewModel.onOpenPullMenu}
      >
        <label value="Menu · 下拉菜单" font={systemBoldFont(13)} color={primaryText} height={18} />
        <layout flexDirection="row" alignItems="center" height={15}>
          <label value={menuChoice} font={systemFont(11)} color={subText} height={15} />
          <GlassIcon name="chevronDown" size={11} color={subText} marginLeft={2} />
        </layout>
        {badgeCount > 0 ? (
          <view
            position="absolute"
            right={10}
            top={10}
            width={22}
            height={22}
            borderRadius={11}
            backgroundColor={t.theme.destructive}
            justifyContent="center"
            alignItems="center"
          >
            <label value={`${badgeCount}`} font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={18} height={14} />
          </view>
        ) : undefined}
      </LiquidGlass>
    </view>;
  }
}
