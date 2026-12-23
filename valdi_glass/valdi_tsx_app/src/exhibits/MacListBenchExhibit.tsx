import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { Exhibit, ExhibitViewModel } from './Exhibit';

interface MacTableRow {
  id: number;
  name: string;
  cat: number;
  gpuMs: number;
  memMb: number;
}

const MAC_TABLE_ROWS: MacTableRow[] = [
  { id: 1, name: 'WindowServer',     cat: 1, gpuMs: 0.42, memMb: 48.2 },
  { id: 2, name: 'QuartzCore · 合成', cat: 1, gpuMs: 0.18, memMb: 16.4 },
  { id: 3, name: 'LiquidGlass 渲染',  cat: 1, gpuMs: 1.15, memMb: 24.8 },
  { id: 4, name: 'Vulkan TBDR 管线',  cat: 2, gpuMs: 0.31, memMb: 11.2 },
  { id: 5, name: 'AppleSpring 物理',  cat: 2, gpuMs: 0.04, memMb: 2.6  },
  { id: 6, name: 'CoreText 字库缓存', cat: 2, gpuMs: 0.22, memMb: 8.4  },
];

const OUTLINE_FOLDERS: Array<{ icon: string; title: string; sub: string; children: string[] }> = [
  {
    icon: '◈',
    title: '系统图形与材质',
    sub: 'QuartzCore · 光学合成层',
    children: ['CABackdropLayer 三层隔离', 'CASpringAnimation 解析弹簧', 'CAFilterVariableBlur 渐进模糊'],
  },
  {
    icon: '❖',
    title: '桌面与访达组件',
    sub: 'SwiftUI · macOS Tahoe',
    children: ['OutlineGroup 树形文稿大纲', 'Table 多列可排序监视表', 'InsetListStyle 分组列表'],
  },
  {
    icon: '⚡',
    title: '底层硬件加速',
    sub: 'Vulkan 1.1 · 移动 TBDR',
    children: ['16px 瓦片对齐局部重绘', 'ClipRect 圆角视锥剔除', '帧内零阻塞增量字库上传'],
  },
];

const STREAM_ITEMS: Array<{ icon: string; title: string; sub: string; meta: string }> = [
  { icon: '✦', title: '隔空投送与接力',   sub: '仅限联系人 · 附近设备可发现',   meta: '已开启' },
  { icon: '◐', title: '外观与液态材质',   sub: '自动适应壁纸色温与环境光',     meta: '自动'   },
  { icon: '◎', title: '显示器与刷新率',   sub: 'ProMotion 自适应 120Hz 同步',  meta: '120Hz'  },
  { icon: '❖', title: '调度中心与台前调度', sub: '最近使用应用在左侧玻璃栏常驻', meta: '标准'   },
  { icon: '♫', title: '空间音频与声场',   sub: '头部追踪 · 个性化频响配置',    meta: '通透'   },
  { icon: '⛨', title: '隐私与硬件安全',   sub: '端侧独立沙箱 · 零后台越权唤醒', meta: '受保护' },
];

const SCOPE_CATEGORIES: Array<{ label: string; id: number }> = [
  { label: '全部', id: 0 },
  { label: '图形', id: 1 },
  { label: '核心', id: 2 },
];

/** Rows in the settings stream below the outline and the table. */
const STREAM_ROW_COUNT = 108;
/** Row ids of the stream start above the table's, so one selection covers both lists. */
const STREAM_ID_BASE = 100;
/** How far the fling button scrolls, in points. */
const FLING_DISTANCE = 1800;

interface MacListBenchState {
  tableSortCol: number;    // 0=name, 1=gpuMs, 2=memMb
  tableSortAsc: boolean;
  tableSelectedId: number;
  outlineOpenMask: number; // one bit per outline folder, set while it is open
  sidebarCat: number;      // 0=all, otherwise the category shown
}

/**
 * The list benchmark: a collapsible outline, a sortable table and a long stream of rows inside
 * one scroll view.
 */
export class MacListBenchExhibit extends Exhibit<ExhibitViewModel, MacListBenchState> {
  state: MacListBenchState = {
    tableSortCol: 1,
    tableSortAsc: true,
    tableSelectedId: 3,
    outlineOpenMask: 3,
    sidebarCat: 0,
  };

  private readonly scrollRef = new ElementRef();
  private scrollY = 0;

  private readonly categoryHandlers = SCOPE_CATEGORIES.map(cat => () => this.setState({ sidebarCat: cat.id }));
  private readonly folderHandlers = OUTLINE_FOLDERS.map((_, index) => () => {
    this.setState({ outlineOpenMask: this.state.outlineOpenMask ^ (1 << index) });
  });
  private readonly sortHandlers = [0, 1, 2].map(col => () => {
    if (this.state.tableSortCol === col) {
      this.setState({ tableSortAsc: !this.state.tableSortAsc });
    } else {
      this.setState({ tableSortCol: col, tableSortAsc: true });
    }
  });
  private readonly tableRowHandlers: { [id: number]: () => void } = {};
  private readonly streamRowHandlers = Array.from({ length: STREAM_ROW_COUNT }, (_, idx) => () => {
    this.setState({ tableSelectedId: STREAM_ID_BASE + idx + 1 });
  });

  protected memoryKey(): string {
    return 'macListBench';
  }

  onCreate(): void {
    super.onCreate();
    MAC_TABLE_ROWS.forEach(row => {
      this.tableRowHandlers[row.id] = () => this.setState({ tableSelectedId: row.id });
    });
  }

  private onScroll = (e: { x: number; y: number }): void => {
    this.scrollY = e.y;
  };

  private onFling = (): void => {
    const el = this.scrollRef.single();
    if (!el) return;
    let nextY = Math.max(0, this.scrollY + FLING_DISTANCE);
    // Setting the offset it already has would be ignored, so nudge it.
    if (el.getAttribute('contentOffsetY') === nextY) {
      nextY += 0.01;
    }
    el.setAttributes({
      contentOffsetX: 0,
      contentOffsetY: nextY,
      contentOffsetAnimated: true,
    });
  };

  private onScrollToTop = (): void => {
    const el = this.scrollRef.single();
    if (!el) return;
    const topY = el.getAttribute('contentOffsetY') === 0 ? 0.001 : 0;
    el.setAttributes({
      contentOffsetX: 0,
      contentOffsetY: topY,
      contentOffsetAnimated: true,
    });
  };

  onRender(): void {
    const s = this.state;
    const { isLight, primaryText, subText, cardTint, activeMaterial, cardBlur, liveRefract } = this.viewModel.t;

    const quietPillBg = isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.09)';
    const activePillBg = isLight ? 'rgba(255,255,255,0.86)' : 'rgba(255,255,255,0.22)';
    const dividerColor = isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.08)';
    const iconWellBg   = isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)';
    const mutedText    = isLight ? 'rgba(22,22,30,0.40)' : 'rgba(255,255,255,0.42)';

    const sortedTable = MAC_TABLE_ROWS.filter(r => s.sidebarCat === 0 || r.cat === s.sidebarCat).slice();
    sortedTable.sort((a, b) => {
      let cmp = 0;
      if (s.tableSortCol === 0) cmp = a.name.localeCompare(b.name);
      else if (s.tableSortCol === 1) cmp = a.gpuMs - b.gpuMs;
      else cmp = a.memMb - b.memMb;
      return s.tableSortAsc ? cmp : -cmp;
    });

    <view flexDirection="column" width="100%">
      {/* 1. Quiet Apple macOS Finder Scope Bar (monochrome translucent glass pills, zero loud neon colors!) */}
      <view flexDirection="row" alignItems="center" justifyContent="space-between" width="100%" height={30} marginBottom={8} paddingLeft={2} paddingRight={2}>
        <view flexDirection="row" alignItems="center" height={28}>
          {SCOPE_CATEGORIES.forEach((cat, ci) => {
            const sel = s.sidebarCat === cat.id;
            <GlassPressable
              height={26}
              paddingLeft={11}
              paddingRight={11}
              marginRight={ci < 2 ? 5 : 0}
              borderRadius={13}
              backgroundColor={sel ? activePillBg : quietPillBg}
              justifyContent="center"
              alignItems="center"
              onTap={this.categoryHandlers[ci]}
            >
              <label value={cat.label} font={sel ? systemBoldFont(11) : systemFont(11)} textAlign="center" color={sel ? primaryText : subText} />
            </GlassPressable>;
          })}
        </view>

        <view flexDirection="row" alignItems="center" height={28}>
          <LiquidGlass
            width={68}
            height={26}
            marginRight={5}
            borderRadius={13}
            glassBlurRadius={0.8}
            glassTint={isLight ? 'rgba(255,255,255,0.68)' : 'rgba(255,255,255,0.16)'}
            bevelWidth={5}
            refractStrength={6}
            rimIntensity={0.78}
            justifyContent="center"
            alignItems="center"
            onTap={this.onFling}
          >
            <label value="惯性飞滚" font={systemBoldFont(11)} textAlign="center" color={primaryText} width={58} height={15} />
          </LiquidGlass>
          <GlassPressable
            width={40}
            height={26}
            borderRadius={13}
            backgroundColor={quietPillBg}
            justifyContent="center"
            alignItems="center"
            onTap={this.onScrollToTop}
          >
            <label value="置顶" font={systemFont(11)} textAlign="center" color={subText} width={34} height={15} />
          </GlassPressable>
        </view>
      </view>

      {/* 2. Official Valdi <scroll> Viewport (ViewNodeScrollState + Yoga Overflow::Scroll + C++ IOSScroller) */}
      <scroll
        ref={this.scrollRef}
        onScroll={this.onScroll}
        onScrollEnd={this.onScroll}
        width="100%"
        height={442}
        borderRadius={22}
        backgroundColor={isLight ? 'rgba(255,255,255,0.14)' : 'rgba(10,12,22,0.18)'}
        showsVerticalScrollIndicator={true}
        bounces={true}
        paddingLeft={8}
        paddingRight={12}
        paddingTop={8}
        paddingBottom={14}
      >
          {/* SECTION A: macOS Finder OutlineGroup — Single Unified Inset Glass Card with Hairline Separators */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={4} paddingLeft={10} paddingRight={8}>
            <label value="访达文稿大纲" font={systemBoldFont(11)} color={subText} width={140} height={15} />
            <label value="OutlineGroup" font={systemFont(11)} textAlign="right" color={mutedText} width={100} height={15} />
          </view>

          <LiquidGlass
            {...GlassMaterials.panel}
            width="100%"
            borderRadius={18}
            glassBlurRadius={cardBlur}
            glassTint={cardTint}
            refractStrength={liveRefract * 0.75}
            glassMaterial={activeMaterial}
            flexDirection="column"
            paddingTop={4}
            paddingBottom={4}
            marginBottom={14}
          >
            {OUTLINE_FOLDERS.forEach((folder, fi) => {
              const open = ((s.outlineOpenMask >> fi) & 1) === 1;
              <view flexDirection="column" width="100%">
                {fi > 0 ? (
                  <view height={1} marginLeft={46} marginRight={12} backgroundColor={dividerColor} />
                ) : undefined}
                <GlassPressable
                  width="100%"
                  height={46}
                  flexDirection="row"
                  alignItems="center"
                  paddingLeft={12}
                  paddingRight={14}
                  onTap={this.folderHandlers[fi]}
                >
                  <view width={26} height={26} borderRadius={8} backgroundColor={iconWellBg} justifyContent="center" alignItems="center" marginRight={10}>
                    <label value={folder.icon} font={systemBoldFont(13)} textAlign="center" color={primaryText} width={20} height={16} />
                  </view>
                  <view flexDirection="column" flexGrow={1} flexShrink={1} height={34} justifyContent="center">
                    <label value={folder.title} font={systemBoldFont(13)} color={primaryText} width="100%" height={17} />
                    <label value={folder.sub} font={systemFont(11)} color={subText} width="100%" height={14} />
                  </view>
                  <label value={`${folder.children.length}`} font={systemFont(12)} textAlign="right" color={mutedText} width={22} height={16} marginRight={6} />
                  <label value={open ? '⌄' : '›'} font={systemBoldFont(15)} textAlign="right" color={subText} width={14} height={18} />
                </GlassPressable>

                {open ? (
                  <view flexDirection="column" width="100%" paddingBottom={4}>
                    {folder.children.forEach((ch) => {
                      <view
                        width="100%"
                        height={32}
                        flexDirection="row"
                        alignItems="center"
                        paddingLeft={48}
                        paddingRight={14}
                      >
                        <view width={4} height={4} borderRadius={2} backgroundColor={mutedText} marginRight={10} />
                        <label value={ch} font={systemFont(12)} color={subText} flexGrow={1} flexShrink={1} height={16} />
                      </view>;
                    })}
                  </view>
                ) : undefined}
              </view>;
            })}
          </LiquidGlass>

          {/* SECTION B: macOS Activity Monitor Sortable Table — Calm Tabular Hierarchy */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={4} paddingLeft={10} paddingRight={8}>
            <label value="活动监视器" font={systemBoldFont(11)} color={subText} width={140} height={15} />
            <label value="点击列头排序" font={systemFont(11)} textAlign="right" color={mutedText} width={110} height={15} />
          </view>

          <LiquidGlass
            {...GlassMaterials.panel}
            width="100%"
            borderRadius={18}
            glassBlurRadius={cardBlur}
            glassTint={cardTint}
            refractStrength={liveRefract * 0.75}
            glassMaterial={activeMaterial}
            flexDirection="column"
            padding={6}
            marginBottom={14}
          >
            <view
              width="100%"
              height={28}
              flexDirection="row"
              alignItems="center"
              paddingLeft={10}
              paddingRight={10}
              marginBottom={2}
            >
              <GlassPressable flexGrow={1} flexShrink={1} height={26} justifyContent="center" onTap={this.sortHandlers[0]}>
                <label
                  value={`进程名称 ${s.tableSortCol === 0 ? (s.tableSortAsc ? '↑' : '↓') : ''}`}
                  font={systemBoldFont(11)}
                  color={s.tableSortCol === 0 ? primaryText : subText}
                  width="100%"
                  height={15}
                />
              </GlassPressable>
              <GlassPressable width={64} height={26} justifyContent="center" alignItems="flex-end" marginRight={8} onTap={this.sortHandlers[1]}>
                <label
                  value={`GPU ${s.tableSortCol === 1 ? (s.tableSortAsc ? '↑' : '↓') : ''}`}
                  font={systemBoldFont(11)}
                  textAlign="right"
                  color={s.tableSortCol === 1 ? primaryText : subText}
                  width={60}
                  height={15}
                />
              </GlassPressable>
              <GlassPressable width={58} height={26} justifyContent="center" alignItems="flex-end" onTap={this.sortHandlers[2]}>
                <label
                  value={`内存 ${s.tableSortCol === 2 ? (s.tableSortAsc ? '↑' : '↓') : ''}`}
                  font={systemBoldFont(11)}
                  textAlign="right"
                  color={s.tableSortCol === 2 ? primaryText : subText}
                  width={54}
                  height={15}
                />
              </GlassPressable>
            </view>

            <view height={1} marginLeft={8} marginRight={8} marginBottom={3} backgroundColor={dividerColor} />

            {sortedTable.forEach((row, ri) => {
              const isSel = s.tableSelectedId === row.id;
              const zebra = ri % 2 === 1;
              <GlassPressable
                width="100%"
                height={34}
                borderRadius={9}
                backgroundColor={
                  isSel
                    ? (isLight ? 'rgba(0,122,255,0.14)' : 'rgba(255,255,255,0.16)')
                    : (zebra ? (isLight ? 'rgba(0,0,0,0.025)' : 'rgba(255,255,255,0.035)') : 'rgba(0,0,0,0)')
                }
                flexDirection="row"
                alignItems="center"
                paddingLeft={10}
                paddingRight={10}
                onTap={this.tableRowHandlers[row.id]}
              >
                <label value={row.name} font={isSel ? systemBoldFont(12) : systemFont(12)} color={primaryText} flexGrow={1} flexShrink={1} height={16} />
                <label value={`${row.gpuMs.toFixed(2)} ms`} font={systemFont(12)} textAlign="right" color={subText} width={64} height={16} marginRight={8} />
                <label value={`${row.memMb.toFixed(1)} MB`} font={systemFont(12)} textAlign="right" color={mutedText} width={58} height={16} />
              </GlassPressable>;
            })}
          </LiquidGlass>

          {/* SECTION C: 108-Row Apple Settings & System Stream — Sleek Wafer-Thin Glass Cards, Zero Rainbow Clutter */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={6} paddingLeft={10} paddingRight={8}>
            <label value="系统偏好列表" font={systemBoldFont(11)} color={subText} width={140} height={15} />
            <label value="108 项 · 视锥剔除" font={systemFont(11)} textAlign="right" color={mutedText} width={120} height={15} />
          </view>

          {Array.from({ length: STREAM_ROW_COUNT }).forEach((_, idx) => {
            const rowNum = idx + 1;
            const rowCat = (idx % 2) + 1;
            if (s.sidebarCat !== 0 && rowCat !== s.sidebarCat) {
              return;
            }
            const item = STREAM_ITEMS[idx % STREAM_ITEMS.length];
            const isGlassCard = idx % 2 === 0;
            const isPicked = s.tableSelectedId === STREAM_ID_BASE + rowNum;

            if (isGlassCard) {
              <LiquidGlass
                width="100%"
                height={54}
                borderRadius={16}
                marginBottom={6}
                glassBlurRadius={1.25}
                glassTint={isPicked ? (isLight ? 'rgba(255,255,255,0.72)' : 'rgba(255,255,255,0.20)') : cardTint}
                bevelWidth={7}
                refractStrength={7}
                rimIntensity={0.74}
                glassMaterial={activeMaterial}
                flexDirection="row"
                alignItems="center"
                paddingLeft={12}
                paddingRight={14}
                onTap={this.streamRowHandlers[idx]}
              >
                <view width={30} height={30} borderRadius={9} backgroundColor={iconWellBg} justifyContent="center" alignItems="center" marginRight={11}>
                  <label value={item.icon} font={systemBoldFont(13)} textAlign="center" color={primaryText} width={22} height={16} />
                </view>
                <view flexDirection="column" flexGrow={1} flexShrink={1} height={36} justifyContent="center" marginRight={8}>
                  <label value={item.title} font={systemBoldFont(13)} color={primaryText} width="100%" height={17} />
                  <label value={item.sub} font={systemFont(11)} color={subText} width="100%" height={14} />
                </view>
                <label value={item.meta} font={systemFont(12)} textAlign="right" color={mutedText} width={44} height={16} marginRight={4} />
                <label value="›" font={systemBoldFont(15)} textAlign="right" color={mutedText} width={10} height={18} />
              </LiquidGlass>;
            } else {
              <GlassPressable
                width="100%"
                height={46}
                borderRadius={14}
                marginBottom={6}
                backgroundColor={
                  isPicked
                    ? (isLight ? 'rgba(255,255,255,0.62)' : 'rgba(255,255,255,0.16)')
                    : (isLight ? 'rgba(255,255,255,0.34)' : 'rgba(255,255,255,0.06)')
                }
                flexDirection="row"
                alignItems="center"
                paddingLeft={12}
                paddingRight={14}
                onTap={this.streamRowHandlers[idx]}
              >
                <view width={26} height={26} borderRadius={8} backgroundColor={quietPillBg} justifyContent="center" alignItems="center" marginRight={12}>
                  <label value={item.icon} font={systemFont(12)} textAlign="center" color={subText} width={20} height={15} />
                </view>
                <label value={item.title} font={systemFont(13)} color={primaryText} flexGrow={1} flexShrink={1} height={17} />
                <label value={`#${rowNum}`} font={systemFont(11)} textAlign="right" color={mutedText} width={36} height={15} marginRight={4} />
                <label value="›" font={systemBoldFont(14)} textAlign="right" color={mutedText} width={10} height={17} />
              </GlassPressable>;
            }
          })}
      </scroll>
    </view>;
  }
}
