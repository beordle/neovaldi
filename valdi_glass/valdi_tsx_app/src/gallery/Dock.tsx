import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { PullMenuSource } from '../stores/PullMenuStore';
import { GalleryOpticsSource } from '../theme/GalleryOptics';
import { DOCK_HEIGHT, LayoutInsets, PAGE_MARGIN } from './LayoutInsets';

const DOCK_WIDTH = 254;
const DOCK_MINIMIZED_WIDTH = 124;
const DOCK_MERGE_GROUP = 2;
const DOCK_TABS: GlassTabBarItem[] = [
  { label: '控制', icon: 'sparkle' },
  { label: '控件', icon: 'layers' },
  { label: '弹窗', icon: 'bolt' },
  { label: '列表', icon: 'target' },
  { label: '互动', icon: 'record' },
];
const DOCK_TABS_BADGED: GlassTabBarItem[] = DOCK_TABS.map((tab, index) => (index === 3 ? { ...tab, badged: true } : tab));

/** Search filters and the material each one switches the glass to. */
const SEARCH_FILTERS: Array<{ tag: string; material: number }> = [
  { tag: '全部', material: 0 },
  { tag: '液态', material: 0 },
  { tag: '晶体', material: 1 },
  { tag: '玉石', material: 2 },
];

export interface GalleryDockViewModel {
  /** The dock sits clear of the system UI at the bottom and the sides. */
  insets: LayoutInsets;
  activeTab: number;
  tabMinimized: boolean;
  searchExpanded: boolean;
  onSelectTab: (index: number) => void;
  onExpandTabBar: () => void;
  onOpenSearch: () => void;
  onCloseSearch: () => void;
  /** Opens the material sheet, or closes it if it is open. */
  onToggleSheet: () => void;
  /** Replaces the status line under the button styles exhibit. */
  showActionToast: (message: string) => void;
}

interface GalleryDockState {
  searchFilter: string;
}

/**
 * The floating dock on the compositor's overlay layer: the tab bar with the search and sheet
 * buttons in one merge group, or the search pill that replaces them while searching.
 */
export class GalleryDock extends StatefulComponent<GalleryDockViewModel, GalleryDockState> {
  state: GalleryDockState = { searchFilter: SEARCH_FILTERS[0].tag };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);
  // The list tab carries a badge while the pull-down menu's unread count is above zero.
  private readonly pullMenuSource = new PullMenuSource(this);

  private readonly filterHandlers = SEARCH_FILTERS.map(filter => () => {
    this.animate(GlassMotion.settle, () => {
      this.setState({ searchFilter: filter.tag });
      this.opticsSource.store?.selectMaterial(filter.material);
      this.viewModel.showActionToast(`搜索筛选：${filter.tag}`);
    });
  });

  onRender(): void {
    const { insets, activeTab, tabMinimized, searchExpanded } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { isLight, primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    const badged = this.pullMenuSource.resolve().badgeCount > 0;
    <OpticalView
      compositorLayer="overlay"
      position="absolute"
      left={PAGE_MARGIN + insets.leftInset}
      right={PAGE_MARGIN + insets.rightInset}
      bottom={insets.dockBottom}
      height={DOCK_HEIGHT}
      flexDirection="row"
      alignItems="center"
      justifyContent="center"
    >
      {searchExpanded ? (
        <LiquidGlass
          {...GlassMaterials.card}
          width="100%"
          maxWidth={344}
          height={52}
          borderRadius={26}
          glassTint={isLight ? 'rgba(255,255,255,0.68)' : 'rgba(28,32,48,0.52)'}
          glassMaterial={activeMaterial}
          flexDirection="row"
          alignItems="center"
          paddingLeft={14}
          paddingRight={10}
        >
          <GlassIcon name="search" size={20} color={secondaryText} marginRight={8} />
          <view flexDirection="row" alignItems="center" flexGrow={1} flexShrink={1} flexBasis={0} height={34}>
            {SEARCH_FILTERS.forEach((filter, fi) => {
              const selected = this.state.searchFilter === filter.tag;
              <GlassPressable
                flexGrow={1}
                flexShrink={1}
                flexBasis={0}
                maxWidth={54}
                height={30}
                borderRadius={15}
                backgroundColor={selected ? theme.accent : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')}
                justifyContent="center"
                marginRight={6}
                onTap={this.filterHandlers[fi]}
              >
                <label value={filter.tag} font={systemBoldFont(12)} textAlign="center" color={selected ? theme.onAccent : primaryText} height={16} />
              </GlassPressable>;
            })}
          </view>
          <GlassPressable
            width={32}
            height={32}
            borderRadius={16}
            backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.20)'}
            justifyContent="center"
            alignItems="center"
            accessibilityLabel="关闭搜索"
            onTap={this.viewModel.onCloseSearch}
          >
            <GlassIcon name="close" size={17} color={primaryText} />
          </GlassPressable>
        </LiquidGlass>
      ) : (
        <layout flexDirection="row" alignItems="center" justifyContent="center" width="100%" height={DOCK_HEIGHT}>
          <layout
            width={tabMinimized ? DOCK_MINIMIZED_WIDTH : DOCK_WIDTH}
            flexShrink={1}
            marginRight={6}
          >
            <GlassTabBar
              items={badged ? DOCK_TABS_BADGED : DOCK_TABS}
              selectedIndex={activeTab}
              onChange={this.viewModel.onSelectTab}
              minimized={tabMinimized}
              onExpand={this.viewModel.onExpandTabBar}
              mergeGroup={DOCK_MERGE_GROUP}
              material={activeMaterial}
            />
          </layout>
          <layout marginRight={6}>
            <GlassIconButton
              icon="search"
              accessibilityLabel="搜索"
              onTap={this.viewModel.onOpenSearch}
              mergeGroup={DOCK_MERGE_GROUP}
              material={activeMaterial}
            />
          </layout>
          <GlassIconButton
            icon="chevronUp"
            accessibilityLabel="材质面板"
            onTap={this.viewModel.onToggleSheet}
            mergeGroup={DOCK_MERGE_GROUP}
            material={activeMaterial}
          />
        </layout>
      )}
    </OpticalView>;
  }
}
