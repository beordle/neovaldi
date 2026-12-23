import { GLASS_CONTROL_SIZES, GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { SpecimenCase, SpecimenNote, SpecimenRow, noteHeight, rowsHeight } from './Specimen';

/** Height of the tab bar, which the kit draws at one size. */
const TAB_BAR_HEIGHT = GLASS_CONTROL_SIZES.tabBar.height;
/** Width of the bar while it is minimized to one pill. */
const MINIMIZED_BAR_WIDTH = GLASS_METRICS.space(33);

// --- GlassTabBar ---

const TABS_THREE: GlassTabBarItem[] = [
  { label: '收件', icon: 'mail' },
  { label: '星标', icon: 'star' },
  { label: '安全', icon: 'shield', badged: true },
];
const TABS_FIVE: GlassTabBarItem[] = [
  { label: '控制', icon: 'sparkle' },
  { label: '控件', icon: 'layers' },
  { label: '弹窗', icon: 'bolt' },
  { label: '列表', icon: 'target' },
  { label: '互动', icon: 'record', enabled: false },
];

export const GLASS_TAB_BAR_SPECIMEN_HEIGHT = rowsHeight(TAB_BAR_HEIGHT, TAB_BAR_HEIGHT, TAB_BAR_HEIGHT);

interface TabBarSpecimenState {
  three: number;
  five: number;
  collapsing: number;
  minimized: boolean;
}

/**
 * The tab bar with three items, one of them badged, with five, one of them out of use, and minimized to the pill of its
 * selected item. The last expands when its pill is tapped and minimizes again when an item is chosen.
 */
export class GlassTabBarSpecimen extends StatefulComponent<{}, TabBarSpecimenState> {
  state: TabBarSpecimenState = { three: 0, five: 2, collapsing: 1, minimized: true };

  private onThree = (index: number): void => {
    this.setState({ three: index });
  };

  private onFive = (index: number): void => {
    this.setState({ five: index });
  };

  private onCollapsing = (index: number): void => {
    this.setState({ collapsing: index, minimized: true });
  };

  // Called inside the bar's own animation, so the bar widens on it.
  private onExpand = (): void => {
    this.setState({ minimized: false });
  };

  onRender(): void {
    const { three, five, collapsing, minimized } = this.state;
    <SpecimenRow height={TAB_BAR_HEIGHT}>
      <SpecimenCase caption="3 项 · 第三项 badged · showsIcons" height={TAB_BAR_HEIGHT} last={true}>
        <GlassTabBar items={TABS_THREE} selectedIndex={three} onChange={this.onThree} minimized={false} showsIcons={true} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TAB_BAR_HEIGHT}>
      <SpecimenCase caption="5 项 · 第五项 enabled=false" height={TAB_BAR_HEIGHT} last={true}>
        <GlassTabBar items={TABS_FIVE} selectedIndex={five} onChange={this.onFive} minimized={false} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TAB_BAR_HEIGHT} last={true}>
      <SpecimenCase
        caption={minimized ? 'minimized：点胶囊展开（onExpand）' : '已展开：选一项后收起'}
        height={TAB_BAR_HEIGHT}
        align="flex-start"
        last={true}
      >
        <layout width={minimized ? MINIMIZED_BAR_WIDTH : '100%'}>
          <GlassTabBar
            items={TABS_THREE}
            selectedIndex={collapsing}
            onChange={this.onCollapsing}
            minimized={minimized}
            onExpand={this.onExpand}
          />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPager ---

const PAGER_NOTE = [
  '这里没有样品：分页器把不在的页排在',
  '视口旁边，嵌进卡片会画到卡片外。',
  '实物是手机布局的六个页面：常驻，',
  '离开再回来，滚动位置和状态都在。',
];

export const GLASS_PAGER_SPECIMEN_HEIGHT = noteHeight(PAGER_NOTE.length);

/** The pager is shown by the page the catalogue is on, and said to be. */
export class GlassPagerSpecimen extends Component {
  onRender(): void {
    <SpecimenNote lines={PAGER_NOTE} />;
  }
}
