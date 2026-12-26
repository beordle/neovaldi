import { GlassMenuButton } from 'glass_kit/src/GlassMenuButton';
import { GlassMenuItem } from 'glass_kit/src/GlassMenuStore';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

export interface DockTriggersViewModel {
  tabMinimized: boolean;
  onToggleDockMinimized: () => void;
  onSelectTheme: (index: number) => void;
  onOpenMaterialSheet: () => void;
}

/** Two cards: one shrinks the dock to its minimized form, one has a button that grows into a menu. */
export class DockTriggersExhibit extends Component<DockTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private readonly menu: GlassMenuItem[] = [
    { icon: 'sparkle', title: '切换至极光主题', onTap: () => this.viewModel.onSelectTheme(0) },
    { icon: 'moon', title: '切换至经典主题', onTap: () => this.viewModel.onSelectTheme(1) },
    { icon: 'layers', title: '打开材质实验室', onTap: () => this.viewModel.onOpenMaterialSheet() },
    // The menu closes for any item, which is all this one is for.
    { icon: 'close', title: '关闭浮层菜单', role: 'destructive', onTap: () => {} },
  ];

  onRender(): void {
    const { tabMinimized } = this.viewModel;
    const { primaryText, secondaryText } = this.themeSource.resolve();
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
        flexDirection="row"
        alignItems="center"
      >
        <layout flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0}>
          <label {...type.title} value="液态菜单" color={primaryText} />
          <label {...type.caption} value="按钮长成菜单" color={secondaryText} />
        </layout>
        <GlassMenuButton icon="plus" accessibilityLabel="打开液态菜单" items={this.menu} />
      </ExhibitCard>
    </view>;
  }
}
