import { GlassDeferred } from 'glass_kit/src/GlassDeferred';
import { GlassScrollActivity } from 'glass_kit/src/GlassInteraction';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { concentricRadius, GLASS_METRICS, touchExtension } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Padding of the tray the list scrolls in, which the cards inside it are concentric with. */
const TRAY_PADDING = spacing.gap;
const TRAY_CARD_RADIUS = concentricRadius(radius.card, TRAY_PADDING);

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

const OUTLINE_FOLDERS: Array<{ icon: GlassIconName; title: string; sub: string; children: string[] }> = [
  {
    icon: 'layers',
    title: '系统图形与材质',
    sub: 'QuartzCore · 光学合成层',
    children: ['CABackdropLayer 三层隔离', 'CASpringAnimation 解析弹簧', 'CAFilterVariableBlur 渐进模糊'],
  },
  {
    icon: 'smile',
    title: '桌面与访达组件',
    sub: 'SwiftUI · macOS Tahoe',
    children: ['OutlineGroup 树形文稿大纲', 'Table 多列可排序监视表', 'InsetListStyle 分组列表'],
  },
  {
    icon: 'bolt',
    title: '底层硬件加速',
    sub: 'Vulkan 1.1 · 移动 TBDR',
    children: ['16px 瓦片对齐局部重绘', 'ClipRect 圆角视锥剔除', '帧内零阻塞增量字库上传'],
  },
];

const STREAM_ITEMS: Array<{ icon: GlassIconName; title: string; sub: string; meta: string }> = [
  { icon: 'sparkle',  title: '隔空投送与接力',   sub: '仅限联系人 · 附近设备可发现',   meta: '已开启' },
  { icon: 'contrast', title: '外观与液态材质',   sub: '自动适应壁纸色温与环境光',     meta: '自动'   },
  { icon: 'target',   title: '显示器与刷新率',   sub: 'ProMotion 自适应 120Hz 同步',  meta: '120Hz'  },
  { icon: 'layers',   title: '调度中心与台前调度', sub: '最近使用应用在左侧玻璃栏常驻', meta: '标准'   },
  { icon: 'music',    title: '空间音频与声场',   sub: '头部追踪 · 个性化频响配置',    meta: '通透'   },
  { icon: 'shield',   title: '隐私与硬件安全',   sub: '端侧独立沙箱 · 零后台越权唤醒', meta: '受保护' },
];

const SCOPE_CATEGORIES: Array<{ label: string; id: number }> = [
  { label: '全部', id: 0 },
  { label: '图形', id: 1 },
  { label: '核心', id: 2 },
];

/** Height of a row inside an open folder of the outline. */
const OUTLINE_CHILD_HEIGHT = 32;
/** Rows in the settings stream below the outline and the table. */
const STREAM_ROW_COUNT = 108;
/** Row ids of the stream start above the table's, so one selection covers both lists. */
const STREAM_ID_BASE = 100;
/** Heights of the stream's two kinds of row: the glass card and the plain one. */
const STREAM_GLASS_ROW_HEIGHT = 54;
const STREAM_PLAIN_ROW_HEIGHT = 46;
/**
 * When the stream's rows are built if the visitor has not scrolled to them first: one row every
 * `STREAM_BUILD_STEP_MS` once the list has been there for `STREAM_BUILD_START_MS`, so that no
 * frame builds more than a row.
 */
const STREAM_BUILD_START_MS = 500;
const STREAM_BUILD_STEP_MS = 20;
/** The list is never shorter than this, however short the screen: a few rows of each section. */
const LIST_MIN_HEIGHT = 240;
/** How far the fling button scrolls, in points. */
const FLING_DISTANCE = 1800;

interface MacListBenchState {
  tableSortCol: number;    // 0=name, 1=gpuMs, 2=memMb
  tableSortAsc: boolean;
  tableSelectedId: number;
  outlineOpenMask: number; // one bit per outline folder, set while it is open
  sidebarCat: number;      // 0=all, otherwise the category shown
  /** Where the list was scrolled to when the exhibit left the screen. */
  listY: number;
}

/**
 * The list benchmark: a collapsible outline, a sortable table and a long stream of rows inside
 * one scroll view.
 */
export interface MacListBenchViewModel extends ExhibitViewModel {
  /** Height the exhibit may take: what shows of its page above the dock. The list fills what its scope bar leaves. */
  availableHeight: number;
}

export class MacListBenchExhibit extends Exhibit<MacListBenchViewModel, MacListBenchState> {
  state: MacListBenchState = {
    tableSortCol: 1,
    tableSortAsc: true,
    tableSelectedId: 3,
    outlineOpenMask: 3,
    sidebarCat: 0,
    listY: 0,
  };

  private readonly scrollRef = new ElementRef();
  private scrollY = 0;
  private readonly returning = new GlassTask(this);

  private readonly categoryHandlers = SCOPE_CATEGORIES.map(cat => () => this.setState({ sidebarCat: cat.id }));
  private readonly folderHandlers = OUTLINE_FOLDERS.map((_, index) => () => {
    this.animateSpring({ outlineOpenMask: this.state.outlineOpenMask ^ (1 << index) });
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

  protected restingState(): Partial<MacListBenchState> {
    return { listY: this.scrollY };
  }

  onCreate(): void {
    super.onCreate();
    const { listY } = this.state;
    if (listY > 0) {
      // Back where it was, once there is a list to scroll.
      this.returning.after(0, () => {
        this.scrollY = listY;
        this.scrollRef.single()?.setAttributes({ contentOffsetX: 0, contentOffsetY: listY, contentOffsetAnimated: false });
      });
    }
    MAC_TABLE_ROWS.forEach(row => {
      this.tableRowHandlers[row.id] = () => this.setState({ tableSelectedId: row.id });
    });
  }

  // The list says when it is dragged, moves and settles, so that the rows still to be built wait for it.
  private readonly scrollActivity = new GlassScrollActivity(this);

  private onScroll = (e: { x: number; y: number }): void => {
    this.scrollActivity.onScroll();
    this.scrollY = e.y;
  };

  private onScrollEnd = (e: { x: number; y: number }): void => {
    this.scrollActivity.onScrollEnd();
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

  /** What a screen reader says of a column's header: the way the table is sorted by it, if it is. */
  private sortValue(col: number): string {
    const { tableSortCol, tableSortAsc } = this.state;
    return tableSortCol === col ? (tableSortAsc ? '升序' : '降序') : '';
  }

  onRender(): void {
    const s = this.state;
    // A selected row that is not glass is washed with the accent, as a chosen menu row is.
    const { primaryText, secondaryText, surfaceTint, controlFill, platterFill, trackFill, selectionTint, separator, accentWash: selectedRowFill, selectionText, focusTint } =
      this.themeSource.resolve();
    const { activeMaterial, liveRefract } = this.opticsSource.resolve();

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
      <view flexDirection="row" alignItems="center" justifyContent="space-between" width="100%" height={height.pill} marginBottom={spacing.gap} paddingLeft={2} paddingRight={2}>
        <view flexDirection="row" alignItems="center" height={height.pill}>
          {SCOPE_CATEGORIES.forEach((cat, ci) => {
            const sel = s.sidebarCat === cat.id;
            <GlassPillButton
              label={cat.label}
              marginRight={ci < 2 ? spacing.rowGap : 0}
              fillColor={sel ? selectionTint : controlFill}
              contentColor={sel ? selectionText : secondaryText}
              accessibilityStateSelected={sel}
              onTap={this.categoryHandlers[ci]}
            />;
          })}
        </view>

        <view flexDirection="row" alignItems="center" height={height.pill}>
          <GlassPillButton label="惯性飞滚" marginRight={spacing.rowGap} onTap={this.onFling} />
          <GlassPillButton label="置顶" contentColor={secondaryText} onTap={this.onScrollToTop} />
        </view>
      </view>

      {/* 2. Official Valdi <scroll> Viewport (ViewNodeScrollState + Yoga Overflow::Scroll + C++ IOSScroller) */}
      <scroll
        ref={this.scrollRef}
        onDragStart={this.scrollActivity.onDragStart}
        onScroll={this.onScroll}
        onScrollEnd={this.onScrollEnd}
        width="100%"
        height={Math.max(LIST_MIN_HEIGHT, this.viewModel.availableHeight - height.pill - spacing.gap)}
        borderRadius={radius.card}
        backgroundColor={trackFill}
        showsVerticalScrollIndicator={true}
        bounces={true}
        paddingLeft={TRAY_PADDING}
        paddingRight={12}
        paddingTop={TRAY_PADDING}
        paddingBottom={14}
      >
          {/* SECTION A: macOS Finder OutlineGroup — Single Unified Inset Glass Card with Hairline Separators */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={4} paddingLeft={10} paddingRight={8}>
            <label {...type.captionStrong} value="访达文稿大纲" color={secondaryText} width={140} />
            <label {...type.caption} value="OutlineGroup" textAlign="right" color={secondaryText} width={100} />
          </view>

          <ExhibitCard
            material="panel"
            width="100%"
            borderRadius={TRAY_CARD_RADIUS}
            refractStrength={liveRefract * 0.75}
            flexDirection="column"
            paddingTop={4}
            paddingBottom={4}
            marginBottom={14}
          >
            {OUTLINE_FOLDERS.forEach((folder, fi) => {
              const open = ((s.outlineOpenMask >> fi) & 1) === 1;
              <view flexDirection="column" width="100%">
                {fi > 0 ? (
                  <view height={1} marginLeft={46} marginRight={12} backgroundColor={separator} />
                ) : undefined}
                <GlassPressable
                  width="100%"
                  height={46}
                  flexDirection="row"
                  alignItems="center"
                  paddingLeft={12}
                  paddingRight={14}
                  accessibilityValue={open ? '已展开' : '已收起'}
                  onTap={this.folderHandlers[fi]}
                >
                  <view width={height.well} height={height.well} borderRadius={radius.well} backgroundColor={platterFill} justifyContent="center" alignItems="center" marginRight={10}>
                    <GlassIcon name={folder.icon} size={16} color={primaryText} />
                  </view>
                  <view flexDirection="column" flexGrow={1} flexShrink={1} justifyContent="center">
                    <label {...type.bodyStrong} value={folder.title} color={primaryText} width="100%" />
                    <label {...type.caption} value={folder.sub} color={secondaryText} width="100%" />
                  </view>
                  <label {...type.label} value={`${folder.children.length}`} textAlign="right" color={secondaryText} width={22} marginRight={6} />
                  <GlassIcon name="chevronRight" size={14} color={secondaryText} rotation={open ? Math.PI / 2 : 0} />
                </GlassPressable>

                {/* The children stay mounted, so that they fade as the folder closes over them. */}
                  <view
                    flexDirection="column"
                    width="100%"
                    height={open ? folder.children.length * OUTLINE_CHILD_HEIGHT + 4 : 0}
                    opacity={open ? 1 : 0}
                    slowClipping={true}
                    accessibilityNavigation={open ? undefined : 'ignored'}
                  >
                    {folder.children.forEach((ch) => {
                      <view
                        width="100%"
                        height={OUTLINE_CHILD_HEIGHT}
                        flexShrink={0}
                        flexDirection="row"
                        alignItems="center"
                        paddingLeft={48}
                        paddingRight={14}
                      >
                        <view width={4} height={4} borderRadius={2} backgroundColor={secondaryText} marginRight={10} />
                        <label {...type.label} value={ch} color={secondaryText} flexGrow={1} flexShrink={1} />
                      </view>;
                    })}
                  </view>
              </view>;
            })}
          </ExhibitCard>

          {/* SECTION B: macOS Activity Monitor Sortable Table — Calm Tabular Hierarchy */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={4} paddingLeft={10} paddingRight={8}>
            <label {...type.captionStrong} value="活动监视器" color={secondaryText} width={140} />
            <label {...type.caption} value="点击列头排序" textAlign="right" color={secondaryText} width={110} />
          </view>

          <ExhibitCard
            material="panel"
            width="100%"
            borderRadius={TRAY_CARD_RADIUS}
            refractStrength={liveRefract * 0.75}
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
              <GlassPressable flexGrow={1} flexShrink={1} height={26} flexDirection="row" alignItems="center" touchAreaExtensionTop={touchExtension(26)} accessibilityValue={this.sortValue(0)} onTap={this.sortHandlers[0]}>
                <label {...type.captionStrong} value="进程名称" color={s.tableSortCol === 0 ? primaryText : secondaryText} />
                {s.tableSortCol === 0 ? (
                  <GlassIcon name={s.tableSortAsc ? 'arrowUp' : 'arrowDown'} size={13} color={primaryText} marginLeft={3} />
                ) : undefined}
              </GlassPressable>
              <GlassPressable width={64} height={26} flexDirection="row" justifyContent="flex-end" alignItems="center" marginRight={8} touchAreaExtensionTop={touchExtension(26)} accessibilityValue={this.sortValue(1)} onTap={this.sortHandlers[1]}>
                <label {...type.captionStrong} value="GPU" color={s.tableSortCol === 1 ? primaryText : secondaryText} />
                {s.tableSortCol === 1 ? (
                  <GlassIcon name={s.tableSortAsc ? 'arrowUp' : 'arrowDown'} size={13} color={primaryText} marginLeft={3} />
                ) : undefined}
              </GlassPressable>
              <GlassPressable width={58} height={26} flexDirection="row" justifyContent="flex-end" alignItems="center" touchAreaExtensionTop={touchExtension(26)} accessibilityValue={this.sortValue(2)} onTap={this.sortHandlers[2]}>
                <label {...type.captionStrong} value="内存" color={s.tableSortCol === 2 ? primaryText : secondaryText} />
                {s.tableSortCol === 2 ? (
                  <GlassIcon name={s.tableSortAsc ? 'arrowUp' : 'arrowDown'} size={13} color={primaryText} marginLeft={3} />
                ) : undefined}
              </GlassPressable>
            </view>

            <view height={1} marginLeft={8} marginRight={8} marginBottom={3} backgroundColor={separator} />

            {sortedTable.forEach((row, ri) => {
              const isSel = s.tableSelectedId === row.id;
              const zebra = ri % 2 === 1;
              <GlassPressable
                width="100%"
                height={34}
                borderRadius={concentricRadius(TRAY_CARD_RADIUS, 6)}
                backgroundColor={isSel ? selectedRowFill : zebra ? platterFill : 'rgba(0,0,0,0)'}
                flexDirection="row"
                alignItems="center"
                paddingLeft={10}
                paddingRight={10}
                onTap={this.tableRowHandlers[row.id]}
              >
                <label {...(isSel ? type.labelStrong : type.label)} value={row.name} color={primaryText} flexGrow={1} flexShrink={1} />
                <label {...type.label} value={`${row.gpuMs.toFixed(2)} ms`} textAlign="right" color={secondaryText} width={64} marginRight={8} />
                <label {...type.label} value={`${row.memMb.toFixed(1)} MB`} textAlign="right" color={secondaryText} width={58} />
              </GlassPressable>;
            })}
          </ExhibitCard>

          {/* SECTION C: 108-Row Apple Settings & System Stream — Sleek Wafer-Thin Glass Cards, Zero Rainbow Clutter */}
          <view width="100%" flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={6} paddingLeft={10} paddingRight={8}>
            <label {...type.captionStrong} value="系统偏好列表" color={secondaryText} width={140} />
            <label {...type.caption} value="108 项 · 视锥剔除" textAlign="right" color={secondaryText} width={120} />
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

            <GlassDeferred
              key={`stream${rowNum}`}
              height={(isGlassCard ? STREAM_GLASS_ROW_HEIGHT : STREAM_PLAIN_ROW_HEIGHT) + spacing.rowGap}
              buildAfterMs={STREAM_BUILD_START_MS + idx * STREAM_BUILD_STEP_MS}
            >
              {isGlassCard ? (
                <LiquidGlass
                  width="100%"
                  height={STREAM_GLASS_ROW_HEIGHT}
                  borderRadius={TRAY_CARD_RADIUS}
                  marginBottom={spacing.rowGap}
                  glassBlurRadius={1.25}
                  glassTint={isPicked ? focusTint : surfaceTint}
                  bevelWidth={7}
                  refractStrength={7}
                  rimIntensity={0.74}
                  glassMaterial={activeMaterial}
                  flexDirection="row"
                  alignItems="center"
                  paddingLeft={12}
                  paddingRight={14}
                  accessibilityStateSelected={isPicked}
                  onTap={this.streamRowHandlers[idx]}
                >
                  <view width={height.well} height={height.well} borderRadius={radius.well} backgroundColor={platterFill} justifyContent="center" alignItems="center" marginRight={11}>
                    <GlassIcon name={item.icon} size={16} color={primaryText} />
                  </view>
                  <view flexDirection="column" flexGrow={1} flexShrink={1} justifyContent="center" marginRight={8}>
                    <label {...type.bodyStrong} value={item.title} color={primaryText} width="100%" />
                    <label {...type.caption} value={item.sub} color={secondaryText} width="100%" />
                  </view>
                  <label {...type.label} value={item.meta} textAlign="right" color={secondaryText} width={44} marginRight={4} />
                  <layout width={14} marginRight={-4}>
                    {isPicked ? <GlassIcon name="check" size={14} color={primaryText} /> : undefined}
                  </layout>
                </LiquidGlass>
              ) : (
                <GlassPressable
                  width="100%"
                  height={STREAM_PLAIN_ROW_HEIGHT}
                  borderRadius={TRAY_CARD_RADIUS}
                  marginBottom={spacing.rowGap}
                  backgroundColor={isPicked ? selectedRowFill : platterFill}
                  flexDirection="row"
                  alignItems="center"
                  paddingLeft={12}
                  paddingRight={14}
                  accessibilityStateSelected={isPicked}
                  onTap={this.streamRowHandlers[idx]}
                >
                  <view width={height.well} height={height.well} borderRadius={radius.well} backgroundColor={platterFill} justifyContent="center" alignItems="center" marginRight={12}>
                    <GlassIcon name={item.icon} size={14} color={secondaryText} />
                  </view>
                  <label {...type.body} value={item.title} color={primaryText} flexGrow={1} flexShrink={1} />
                  <label {...type.caption} value={`#${rowNum}`} textAlign="right" color={secondaryText} width={36} marginRight={4} />
                  <layout width={14} marginRight={-4}>
                    {isPicked ? <GlassIcon name="check" size={14} color={primaryText} /> : undefined}
                  </layout>
                </GlassPressable>
              )}
            </GlassDeferred>;
          })}
      </scroll>
    </view>;
  }
}
