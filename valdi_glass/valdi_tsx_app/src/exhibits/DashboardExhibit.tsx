import { GlassBarChart } from 'glass_kit/src/GlassBarChart';
import { GlassChartSeries, GlassChartSlice } from 'glass_kit/src/GlassChart';
import { GlassDonutChart } from 'glass_kit/src/GlassDonutChart';
import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GlassLineChart } from 'glass_kit/src/GlassLineChart';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSidebar } from 'glass_kit/src/GlassSidebar';
import { GlassSidebarSection } from 'glass_kit/src/GlassSidebarLayout';
import { GlassSparkline } from 'glass_kit/src/GlassSparkline';
import { GlassTooltip } from 'glass_kit/src/GlassTooltip';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

/** The height of the charts, and of the sidebar beside them. */
const BODY_HEIGHT = GLASS_METRICS.space(52);
/** As wide as its longest label needs, which leaves a phone room for the chart. */
const SIDEBAR_OPEN = GLASS_METRICS.space(28);

const DAYS = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const VISITS: GlassChartSeries[] = [
  { name: '访问', values: [1240, 1480, 1390, 1720, 2160, 2840, 2610] },
  { name: '新访客', values: [420, 510, 480, 640, 890, 1310, 1180] },
];
const ORDERS: GlassChartSeries[] = [
  { name: '网页', values: [32, 41, 38, 44, 56, 71, 64] },
  { name: '手机', values: [48, 52, 61, 58, 74, 96, 88] },
  { name: '门店', values: [18, 14, 16, 21, 29, 46, 39] },
];
const SOURCES: GlassChartSlice[] = [
  { name: '搜索', value: 4820 },
  { name: '直接', value: 3160 },
  { name: '社交', value: 2240 },
  { name: '邮件', value: 1180 },
  { name: '其他', value: 540 },
];
const TREND = VISITS[0].values;

type Page = 'visits' | 'orders' | 'sources';

const TITLES: Record<Page, string> = { visits: '本周访问', orders: '本周订单', sources: '访问来源' };
const SECTIONS: readonly GlassSidebarSection[] = [
  {
    id: 'pages',
    items: [
      { id: 'visits', label: '访问', icon: 'waveform' },
      { id: 'orders', label: '订单', icon: 'cart', badge: '3' },
      { id: 'sources', label: '来源', icon: 'globe' },
    ],
  },
];

interface DashboardState {
  page: Page;
  collapsed: boolean;
}

/** A small dashboard: a sidebar that narrows to icons, whose labels are then tooltips, beside one of three charts. */
export class DashboardExhibit extends Exhibit<ExhibitViewModel, DashboardState> {
  state: DashboardState = { page: 'visits', collapsed: true };

  protected memoryKey(): string {
    return 'dashboard';
  }

  private onSelect = (page: string): void => {
    this.setState({ page: page as Page });
  };

  private onCollapse = (): void => this.animateSpring({ collapsed: !this.state.collapsed });

  onRender(): void {
    const { page, collapsed } = this.state;
    const { primaryText } = this.themeSource.resolve();
    const collapseLabel = collapsed ? '展开侧边栏' : '收起侧边栏';
    <ExhibitCard material="panel" width="100%" marginBottom={spacing.cardGap} flexDirection="column">
      <layout flexDirection="row" alignItems="center" height={height.compact} marginBottom={spacing.gap}>
        <GlassTooltip text={collapseLabel} marginRight={spacing.cardGap}>
          <GlassIconButton icon="sidebar" size={height.compact} onTap={this.onCollapse} accessibilityLabel={collapseLabel} />
        </GlassTooltip>
        <label {...type.title} value={TITLES[page]} color={primaryText} flexGrow={1} flexShrink={1} />
        <layout width={GLASS_METRICS.space(18)}>
          <GlassSparkline values={TREND} />
        </layout>
      </layout>
      <layout flexDirection="row" height={BODY_HEIGHT}>
        <layout flexDirection="column" width={collapsed ? height.menuRow : SIDEBAR_OPEN} height="100%" marginRight={spacing.cardGap}>
          <GlassSidebar flat sections={SECTIONS} selectedId={page} onSelect={this.onSelect} collapsed={collapsed} accessibilityLabel="概览的页面" />
        </layout>
        <layout flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" justifyContent="center">
          {page === 'visits' ? (
            <GlassLineChart key="visits" labels={DAYS} series={VISITS} area={true} height={BODY_HEIGHT} accessibilityLabel="本周每天的访问" />
          ) : page === 'orders' ? (
            <GlassBarChart key="orders" labels={DAYS} series={ORDERS} stacked={true} height={BODY_HEIGHT} accessibilityLabel="本周每天的订单" />
          ) : (
            <GlassDonutChart key="sources" slices={SOURCES} totalLabel="访问" size={GLASS_METRICS.space(28)} accessibilityLabel="访问来自哪里" />
          )}
        </layout>
      </layout>
    </ExhibitCard>;
  }
}
