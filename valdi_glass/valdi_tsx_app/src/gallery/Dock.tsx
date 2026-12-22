import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

const DOCK_WIDTH = 254;
const DOCK_MINIMIZED_WIDTH = 124;
const DOCK_MERGE_GROUP = 2;
const DOCK_TABS: GlassTabBarItem[] = [
  { label: '控制', glyph: '✦' },
  { label: '控件', glyph: '◈' },
  { label: '弹窗', glyph: '⚡' },
  { label: '列表', glyph: '◎' },
  { label: '互动', glyph: '◉' },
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
  app: TahoeGlassController;
  t: ThemeTokens;
  /** Distance from the bottom of the screen, clear of system UI. */
  bottom: number;
  activeTab: number;
  tabMinimized: boolean;
  searchExpanded: boolean;
  /** Whether the list tab carries an unread badge. */
  badged: boolean;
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

  private readonly filterHandlers = SEARCH_FILTERS.map(filter => () => {
    this.animate(GlassMotion.settle, () => {
      this.setState({ searchFilter: filter.tag });
      this.viewModel.app.setState({ glassMaterial: filter.material, actionToast: `搜索筛选：${filter.tag}` });
    });
  });

  private onCloseSearch = (): void => {
    this.viewModel.app.animateSpring({ searchExpanded: false }, GlassMotion.dismiss);
  };

  onRender(): void {
    const { app, t, bottom, activeTab, tabMinimized, searchExpanded, badged } = this.viewModel;
    const { theme, isLight, primaryText, subText, activeMatFlags } = t;
    <OpticalView
      compositorLayer="overlay"
      position="absolute"
      left={16}
      right={16}
      bottom={bottom}
      height={56}
      flexDirection="row"
      alignItems="center"
      justifyContent="center"
    >
      {searchExpanded ? (
        <LiquidGlass
          width="100%"
          maxWidth={344}
          height={52}
          borderRadius={26}
          glassBlurRadius={1.35}
          glassTint={isLight ? 'rgba(255,255,255,0.68)' : 'rgba(28,32,48,0.52)'}
          bevelWidth={16}
          refractStrength={16}
          rimIntensity={1.15}
          materialFlags={activeMatFlags}
          flexDirection="row"
          alignItems="center"
          paddingLeft={14}
          paddingRight={10}
        >
          <label value="⌕" font={systemBoldFont(18)} color={subText} width={22} height={22} marginRight={6} />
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
                backgroundColor={selected ? '#0A84FF' : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')}
                justifyContent="center"
                marginRight={6}
                onTap={this.filterHandlers[fi]}
              >
                <label value={filter.tag} font={systemBoldFont(12)} textAlign="center" color={selected ? '#FFFFFF' : primaryText} height={16} />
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
            onTap={this.onCloseSearch}
          >
            <label value="×" font={systemBoldFont(16)} textAlign="center" color={primaryText} width={20} height={18} />
          </GlassPressable>
        </LiquidGlass>
      ) : (
        <layout flexDirection="row" alignItems="center" justifyContent="center" width="100%" height={56}>
          <layout
            width={tabMinimized ? DOCK_MINIMIZED_WIDTH : DOCK_WIDTH}
            flexShrink={1}
            marginRight={6}
          >
            <GlassTabBar
              items={badged ? DOCK_TABS_BADGED : DOCK_TABS}
              selectedIndex={activeTab}
              onChange={app.onSelectTab}
              theme={theme}
              minimized={tabMinimized}
              onExpand={app.onExpandTabBar}
              mergeGroup={DOCK_MERGE_GROUP}
              materialFlags={activeMatFlags}
            />
          </layout>
          <layout marginRight={6}>
            <GlassIconButton
              glyph="⌕"
              accessibilityLabel="搜索"
              onTap={app.onOpenSearch}
              theme={theme}
              mergeGroup={DOCK_MERGE_GROUP}
              materialFlags={activeMatFlags}
            />
          </layout>
          <GlassIconButton
            glyph="▴"
            accessibilityLabel="材质面板"
            onTap={app.onToggleSheet}
            theme={theme}
            mergeGroup={DOCK_MERGE_GROUP}
            materialFlags={activeMatFlags}
          />
        </layout>
      )}
    </OpticalView>;
  }
}
