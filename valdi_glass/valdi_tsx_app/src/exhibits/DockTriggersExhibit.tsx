import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface DockTriggersViewModel {
  t: ThemeTokens;
  tabMinimized: boolean;
  menuOpen: boolean;
  onToggleDockMinimized: () => void;
  onToggleMenu: () => void;
}

/** Two cards: one shrinks the dock to its minimized form, one opens the popover menu. */
export class DockTriggersExhibit extends Component<DockTriggersViewModel> {
  onRender(): void {
    const { t, tabMinimized, menuOpen } = this.viewModel;
    const { primaryText, subText, cardTint, activeMaterial, cardBlur } = t;
    <view flexDirection="row" height={78} marginBottom={12}>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={78}
        marginRight={10}
        borderRadius={22}
        glassBlurRadius={cardBlur}
        glassTint={cardTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={14}
        onTap={this.viewModel.onToggleDockMinimized}
      >
        <label value="Dock 收缩" font={systemBoldFont(14)} color={primaryText} height={20} />
        <label value={tabMinimized ? '已最小化 · 点击展开' : 'tabBarMinimize'} font={systemFont(11)} color={subText} height={16} />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={78}
        borderRadius={22}
        glassBlurRadius={cardBlur}
        glassTint={menuOpen ? withAlpha(t.theme.accent, 0.42) : cardTint}
        refractStrength={menuOpen ? 22 : 14}
        edrSpecularGain={menuOpen ? 2.1 : 1.5}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={14}
        onTap={this.viewModel.onToggleMenu}
      >
        <layout flexDirection="row" alignItems="center" height={20}>
          <label value="液态菜单" font={systemBoldFont(14)} color={primaryText} height={20} />
          <GlassIcon name="chevronDown" size={14} color={primaryText} marginLeft={2} />
        </layout>
        <label value="Glass Popover" font={systemFont(11)} color={subText} height={16} />
      </LiquidGlass>
    </view>;
  }
}
