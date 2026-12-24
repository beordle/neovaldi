import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { PullMenuSource } from '../stores/PullMenuStore';
import { GalleryOpticsSource } from '../theme/GalleryOptics';
import { DOCK_HEIGHT, LayoutInsets, PAGE_MARGIN } from './LayoutInsets';

const { height, spacing } = GLASS_METRICS;

const DOCK_WIDTH = 254;
const DOCK_MINIMIZED_WIDTH = 124;
/** The search pill, on a screen with room for it. */
const SEARCH_WIDTH = 344;
const SEARCH_HEIGHT = 52;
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
  /** Width of the dock, and where its search button is in it: what the search pill grows from. Zero until laid out. */
  rowWidth: number;
  searchButton: { x: number; width: number; height: number };
}

/**
 * The floating dock on the compositor's overlay layer: the tab bar with the search and sheet
 * buttons in one merge group, and the search pill that takes their place while searching.
 */
export class GalleryDock extends StatefulComponent<GalleryDockViewModel, GalleryDockState> {
  state: GalleryDockState = { searchFilter: SEARCH_FILTERS[0].tag, rowWidth: 0, searchButton: { x: 0, width: 0, height: 0 } };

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

  private onRowLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.rowWidth) {
      this.setState({ rowWidth: frame.width });
    }
  };

  private onSearchButtonLayout = ({ x, width, height }: ElementFrame): void => {
    const { searchButton } = this.state;
    if (x !== searchButton.x || width !== searchButton.width || height !== searchButton.height) {
      this.setState({ searchButton: { x, width, height } });
    }
  };

  onRender(): void {
    const { insets, activeTab, tabMinimized, searchExpanded } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { controlFill, primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    const badged = this.pullMenuSource.resolve().badgeCount > 0;
    const { rowWidth, searchButton } = this.state;
    const openWidth = Math.min(rowWidth, SEARCH_WIDTH);
    const searchHeight = searchExpanded ? SEARCH_HEIGHT : searchButton.height;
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
      {/* Both stay mounted: the search pill grows out of the button that opens it, over the fading bar. */}
      <view
        flexDirection="row"
        alignItems="center"
        justifyContent="center"
        width="100%"
        height={DOCK_HEIGHT}
        opacity={searchExpanded ? 0 : 1}
        touchEnabled={!searchExpanded}
        accessibilityNavigation={searchExpanded ? 'ignored' : undefined}
        onLayout={this.onRowLayout}
      >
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
            glassMaterial={activeMaterial}
          />
        </layout>
        <layout marginRight={6} onLayout={this.onSearchButtonLayout}>
          <GlassIconButton
            icon="search"
            accessibilityLabel="搜索"
            onTap={this.viewModel.onOpenSearch}
            mergeGroup={DOCK_MERGE_GROUP}
            glassMaterial={activeMaterial}
          />
        </layout>
        <GlassIconButton
          icon="chevronUp"
          accessibilityLabel="材质面板"
          onTap={this.viewModel.onToggleSheet}
          mergeGroup={DOCK_MERGE_GROUP}
          glassMaterial={activeMaterial}
        />
      </view>
      <LiquidGlass
        {...GlassMaterials.card}
        position="absolute"
        left={searchExpanded ? (rowWidth - openWidth) / 2 : searchButton.x}
        top={(DOCK_HEIGHT - searchHeight) / 2}
        width={searchExpanded ? openWidth : searchButton.width}
        height={searchHeight}
        opacity={searchExpanded ? 1 : 0}
        touchEnabled={searchExpanded}
        accessibilityNavigation={searchExpanded ? undefined : 'ignored'}
        clipToBounds={true}
        borderRadius={pillRadius(searchHeight)}
        glassTint={theme.chromeTint}
        glassMaterial={activeMaterial}
        flexDirection="row"
        alignItems="center"
        paddingLeft={14}
        paddingRight={10}
      >
        <GlassIcon name="search" size={20} color={secondaryText} marginRight={8} />
        <view flexDirection="row" alignItems="center" flexGrow={1} flexShrink={1} flexBasis={0} height={height.pill}>
          {SEARCH_FILTERS.forEach((filter, fi) => {
            const selected = this.state.searchFilter === filter.tag;
            <GlassPillButton
              label={filter.tag}
              role={selected ? 'accent' : 'normal'}
              accessibilityStateSelected={selected}
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              maxWidth={54}
              paddingLeft={0}
              paddingRight={0}
              marginRight={spacing.rowGap}
              onTap={this.filterHandlers[fi]}
            />;
          })}
        </view>
        <GlassPressable
          width={32}
          height={32}
          borderRadius={pillRadius(32)}
          {...touchArea(32, 32)}
          backgroundColor={controlFill}
          justifyContent="center"
          alignItems="center"
          accessibilityLabel="关闭搜索"
          onTap={this.viewModel.onCloseSearch}
        >
          <GlassIcon name="close" size={17} color={primaryText} />
        </GlassPressable>
      </LiquidGlass>
    </OpticalView>;
  }
}
