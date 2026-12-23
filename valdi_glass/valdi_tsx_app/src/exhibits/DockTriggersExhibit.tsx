import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

export interface DockTriggersViewModel {
  tabMinimized: boolean;
  menuOpen: boolean;
  onToggleDockMinimized: () => void;
  onToggleMenu: () => void;
}

/** Two cards: one shrinks the dock to its minimized form, one opens the popover menu. */
export class DockTriggersExhibit extends Component<DockTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { tabMinimized, menuOpen } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const menuText = menuOpen ? theme.onAccentTint : primaryText;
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
        onTap={this.viewModel.onToggleDockMinimized}
      >
        <label {...type.title} value="Dock 收缩" color={primaryText} />
        <label {...type.caption} value={tabMinimized ? '已最小化 · 点击展开' : 'tabBarMinimize'} color={secondaryText} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        glassTint={menuOpen ? theme.accentTint : undefined}
        refractStrength={menuOpen ? 22 : 14}
        edrSpecularGain={menuOpen ? 2.1 : 1.5}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onToggleMenu}
      >
        <layout flexDirection="row" alignItems="center" height={type.title.height}>
          <label {...type.title} value="液态菜单" color={menuText} />
          <GlassIcon name="chevronDown" size={14} color={menuText} marginLeft={2} />
        </layout>
        <label {...type.caption} value="Glass Popover" color={menuOpen ? theme.onAccentTint : secondaryText} />
      </ExhibitCard>
    </view>;
  }
}
