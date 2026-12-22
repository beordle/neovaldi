import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DRAG_ENDED, TouchPointEvent } from '../exhibits/Exhibit';
import {
  GLASS_MATERIALS,
  LayoutInsets,
  PICKER_MODES,
  SWATCH_COLORS,
  TahoeGlassController,
  TahoeGlassState,
  ThemeTokens,
} from '../theme/tokens';

const MENU_CHOICES: string[] = ['空间音频', '自适应降噪', '通透模式', '关闭声场'];
const WEEKDAY_LABELS: string[] = ['日', '一', '二', '三', '四', '五', '六'];
// Dec 2026 calendar rows (Sun..Sat; Dec 1 = Tue). 0 marks a cell outside the month.
const CAL_WEEKS: number[][] = [
  [0, 0, 1, 2, 3, 4, 5],
  [6, 7, 8, 9, 10, 11, 12],
  [13, 14, 15, 16, 17, 18, 19],
  [20, 21, 22, 23, 24, 25, 26],
  [27, 28, 29, 30, 31, 0, 0],
];

/** What every overlay is given: the gallery's actions, the theme, and whether it is showing. */
interface OverlayViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  open: boolean;
}

/** A menu row: its title, its text colour if not the default, and what a tap does. */
interface MenuRow {
  title: string;
  color?: string;
  onTap: () => void;
}

/** Popover menu anchored under the card that opens it. */
class PopoverMenuOverlay extends Component<OverlayViewModel> {
  private close(): void {
    this.viewModel.app.animateSpring({ menuOpen: false }, GlassMotion.dismiss);
  }

  private readonly rows: MenuRow[] = [
    { title: '✦ 切换至极光主题', onTap: () => { this.viewModel.app.onSelectNav(0); this.close(); } },
    { title: '☾ 切换至暗夜主题', onTap: () => { this.viewModel.app.onSelectNav(1); this.close(); } },
    { title: '◈ 打开材质实验室', onTap: () => { this.viewModel.app.onToggleSheet(); this.close(); } },
    { title: '× 关闭浮层菜单',   onTap: () => this.close() },
  ];

  onRender(): void {
    const { app, t, open } = this.viewModel;
    const { isLight, primaryText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissMenu} placement="free">
      <LiquidGlass
        position="absolute"
        right={20}
        top={358}
        width={216}
        height={176}
        borderRadius={24}
        glassBlurRadius={1.85}
        glassTint={isLight ? 'rgba(255,255,255,0.72)' : 'rgba(24,28,44,0.62)'}
        bevelWidth={20}
        refractStrength={20}
        rimIntensity={1.2}
        edrSpecularGain={1.7}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={10}
      >
        {this.rows.forEach((row, ri) => {
          <GlassPressable
            width="100%"
            height={36}
            borderRadius={12}
            marginBottom={ri < 3 ? 4 : 0}
            backgroundColor={ri === 3 ? 'rgba(255,59,48,0.22)' : (isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)')}
            justifyContent="center"
            paddingLeft={12}
            onTap={row.onTap}
          >
            <label value={row.title} font={systemBoldFont(13)} color={ri === 3 ? '#FF6B6B' : primaryText} width={180} height={18} />
          </GlassPressable>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}

const SHEET_HEIGHT = 236;
/** A sheet released after being dragged down further than this closes. */
const SHEET_DISMISS_DRAG = 75;
/** How far down the sheet follows the finger. */
const SHEET_MAX_DRAG = 280;
/** How far the closed sheet is parked below the screen edge. */
const SHEET_PARKED_MARGIN = 32;

interface MaterialSheetViewModel extends OverlayViewModel {
  glassMaterial: number;
  /** Height of the strip covered by system UI at the bottom; the sheet extends through it. */
  bottomInset: number;
}

interface MaterialSheetState {
  dragY: number; // offset under the finger: positive is down, negative is rubber-banded up
}

/**
 * Bottom sheet for picking the glass material. It follows a downward drag one to one, resists an
 * upward one, and closes when released far enough down. Its backdrop blur and bend fade with it.
 */
class MaterialSheet extends StatefulComponent<MaterialSheetViewModel, MaterialSheetState> {
  state: MaterialSheetState = { dragY: 0 };

  private dragging = false;

  private readonly materialHandlers = GLASS_MATERIALS.map((_, index) => () => {
    this.viewModel.app.animateSpring({ glassMaterial: index });
  });

  private onTouchStart = (): void => {
    this.dragging = true;
  };

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) {
      this.onTouchEnd();
      return;
    }
    const dy = e.deltaY ?? 0;
    const offset = dy < 0 ? -(1 - 1 / (((-dy) * 0.55) / 60 + 1)) * 60 : Math.min(SHEET_MAX_DRAG, dy);
    this.dragging = true;
    this.setState({ dragY: offset });
  };

  private onTouchEnd = (): void => {
    if (!this.dragging && this.state.dragY === 0) return;
    const dismiss = this.state.dragY > SHEET_DISMISS_DRAG;
    this.dragging = false;
    this.animate(GlassMotion.settle, () => {
      if (dismiss) {
        this.viewModel.app.setState({ sheetOpen: false });
      }
      this.setState({ dragY: 0 });
    });
  };

  onRender(): void {
    const { app, t, open, glassMaterial, bottomInset } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    const { dragY } = this.state;
    const progress = open ? Math.max(0, Math.min(1, 1 - dragY / SHEET_HEIGHT)) : 0;
    <LiquidGlass
      position="absolute"
      left={12}
      right={12}
      bottom={open ? -dragY : -SHEET_HEIGHT - bottomInset - SHEET_PARKED_MARGIN}
      height={SHEET_HEIGHT + bottomInset}
      borderRadius={30}
      glassBlurRadius={Math.max(0.15, 1.85 * progress)}
      glassTint={isLight ? 'rgba(255,255,255,0.58)' : 'rgba(22,26,42,0.44)'}
      bevelWidth={22}
      refractStrength={20 * progress}
      rimIntensity={1.15}
      edrSpecularGain={1.55}
      materialFlags={activeMatFlags}
      flexDirection="column"
      padding={18}
      onTouchStart={this.onTouchStart}
      onDrag={this.onDrag}
      onTouchEnd={this.onTouchEnd}
    >
      {/* Grabber */}
      <view
        width={44}
        height={5}
        borderRadius={2.5}
        backgroundColor={isLight ? 'rgba(0,0,0,0.28)' : 'rgba(255,255,255,0.45)'}
        alignSelf="center"
        marginBottom={14}
      />
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={28} marginBottom={12}>
        <label value="Apple Glass 材质实验室" font={systemBoldFont(17)} color={primaryText} width={220} height={22} />
        <GlassPressable
          width={56}
          height={28}
          borderRadius={14}
          backgroundColor={isLight ? 'rgba(0,0,0,0.09)' : 'rgba(255,255,255,0.18)'}
          justifyContent="center"
          alignItems="center"
          onTap={app.onToggleSheet}
        >
          <label value="完成" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={44} height={16} />
        </GlassPressable>
      </view>
      <label
        value="SwiftUI Glass.regular / .clear · QuartzCore 4 介质实时切换"
        font={systemFont(11)}
        color={subText}
        height={16}
        marginBottom={14}
      />
      <view flexDirection="row" height={46} marginBottom={12}>
        {GLASS_MATERIALS.forEach((m, mi) => {
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={46}
            marginRight={mi < 3 ? 8 : 0}
            borderRadius={16}
            backgroundColor={
              glassMaterial === mi
                ? '#0A84FF'
                : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')
            }
            justifyContent="center"
            alignItems="center"
            onTap={this.materialHandlers[mi]}
          >
            <label
              value={m.label}
              font={systemBoldFont(13)}
              textAlign="center"
              color={glassMaterial === mi ? '#FFFFFF' : primaryText}
              width={72}
              height={18}
            />
          </GlassPressable>;
        })}
      </view>
      <label
        value="提示：向下拖拽顶部横条可跟手关闭，向上拉带 0.55 橡皮筋阻尼"
        font={systemFont(11)}
        color={subText}
        textAlign="center"
        height={16}
      />
    </LiquidGlass>;
  }
}

interface NotificationBannerViewModel extends OverlayViewModel {
  /** Top of the banner while showing, clear of system UI. */
  top: number;
}

/** Banner that drops in from above the screen; a tap sends it back. */
class NotificationBanner extends Component<NotificationBannerViewModel> {
  private onTap = (): void => {
    this.viewModel.app.animateSpring({ bannerOpen: false }, GlassMotion.dismiss);
  };

  onRender(): void {
    const { t, open, top } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    <LiquidGlass
      position="absolute"
      left="4%"
      top={open ? top : -96}
      width="92%"
      height={64}
      borderRadius={32}
      glassBlurRadius={2.2}
      glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,38,0.80)'}
      bevelWidth={18}
      refractStrength={18}
      rimIntensity={1.25}
      edrSpecularGain={1.75}
      materialFlags={activeMatFlags}
      flexDirection="row"
      alignItems="center"
      paddingLeft={14}
      paddingRight={16}
      onTap={this.onTap}
    >
      <view width={36} height={36} borderRadius={18} backgroundColor="#30D158" justifyContent="center" alignItems="center" marginRight={12}>
        <label value="✓" font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={24} height={22} />
      </view>
      <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={38} justifyContent="center">
        <label value="AirDrop · Liquid Glass 已就绪" font={systemBoldFont(14)} color={primaryText} height={19} />
        <label value="点击横幅由 C++ AppleSpring 弹性收起" font={systemFont(11)} color={subText} height={16} />
      </view>
    </LiquidGlass>;
  }
}

/** Centered alert dialog with a cancel and a confirm button. */
class AlertOverlay extends Component<OverlayViewModel> {
  onRender(): void {
    const { app, t, open } = this.viewModel;
    const { theme, isLight, primaryText, subText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissAlert} placement="center" scrimColor="rgba(0,0,0,0.32)">
      <LiquidGlass
        width={300}
        maxWidth="100%"
        height={196}
        borderRadius={30}
        glassBlurRadius={1.9}
        glassTint={isLight ? 'rgba(255,255,255,0.76)' : 'rgba(26,30,48,0.66)'}
        bevelWidth={22}
        refractStrength={20}
        rimIntensity={1.2}
        edrSpecularGain={1.7}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={20}
      >
        <label value="应用 Liquid Glass 材质？" font={systemBoldFont(17)} textAlign="center" color={primaryText} width={260} height={24} marginBottom={8} />
        <label
          value="基于 macOS 26 QuartzCore 光学内核"
          font={systemFont(12)}
          textAlign="center"
          color={subText}
          width={260}
          height={18}
        />
        <label
          value="C++ VSync 解析弹簧 · 60/120Hz 零降级"
          font={systemFont(12)}
          textAlign="center"
          color={subText}
          width={260}
          height={18}
          marginBottom={20}
        />
        <layout flexDirection="row">
          <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}>
            <GlassButton label="取消" onTap={app.onDismissAlert} theme={theme} />
          </layout>
          <layout flexGrow={1} flexShrink={1} flexBasis={0}>
            <GlassButton label="确认启用" role="prominent" onTap={app.onConfirmAlert} theme={theme} />
          </layout>
        </layout>
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface ActionSheetViewModel extends OverlayViewModel {
  bottomInset: number;
}

/** Action sheet rising from the bottom edge, with its cancel pill underneath. */
class ActionSheetOverlay extends Component<ActionSheetViewModel> {
  private readonly actions: MenuRow[] = [
    {
      title: '导出 4K 无损光学快照',
      color: '#0A84FF',
      onTap: () => this.viewModel.app.animateSpring({ actionSheetOpen: false, bannerOpen: true }, GlassMotion.open),
    },
    {
      title: '切换至 Faceted Crystal 晶体',
      onTap: () => this.viewModel.app.animateSpring({ actionSheetOpen: false, glassMaterial: 1 }, GlassMotion.dismiss),
    },
    {
      title: '重置全部光学参数',
      color: '#FF453A',
      onTap: () => this.viewModel.app.onResetOptics(),
    },
  ];

  private onCancel = (): void => {
    this.viewModel.app.animateSpring({ actionSheetOpen: false }, GlassMotion.dismiss);
  };

  onRender(): void {
    const { app, t, open, bottomInset } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissActionSheet} placement="bottom" scrimColor="rgba(0,0,0,0.34)" edgeInset={24 + bottomInset}>
      <LiquidGlass
        width="92%"
        height={208}
        marginBottom={10}
        borderRadius={28}
        glassBlurRadius={2.1}
        glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
        bevelWidth={20}
        refractStrength={18}
        rimIntensity={1.2}
        edrSpecularGain={1.7}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={12}
      >
        <label value="Liquid Glass 渲染操作" font={systemFont(12)} textAlign="center" color={subText} width="100%" height={20} marginBottom={8} />
        {this.actions.forEach((act, ai) => {
          <GlassPressable
            width="100%"
            height={48}
            borderRadius={16}
            marginBottom={ai < 2 ? 6 : 0}
            backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'}
            justifyContent="center"
            alignItems="center"
            onTap={act.onTap}
          >
            <label value={act.title} font={systemBoldFont(15)} textAlign="center" color={act.color ?? primaryText} width={260} height={20} />
          </GlassPressable>;
        })}
      </LiquidGlass>
      <LiquidGlass
        width="92%"
        height={54}
        borderRadius={27}
        glassBlurRadius={2.0}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(32,36,56,0.82)'}
        bevelWidth={18}
        refractStrength={16}
        rimIntensity={1.2}
        materialFlags={activeMatFlags}
        justifyContent="center"
        alignItems="center"
        onTap={this.onCancel}
      >
        <label value="取消" font={systemBoldFont(16)} textAlign="center" color="#0A84FF" width={120} height={22} />
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface PreviewMenuViewModel extends OverlayViewModel {
  pickerIdx: number;
}

/** Context menu with a preview card lifted above it. */
class PreviewMenuOverlay extends Component<PreviewMenuViewModel> {
  private close(): void {
    this.viewModel.app.animateSpring({ previewMenuOpen: false }, GlassMotion.dismiss);
  }

  private readonly rows: MenuRow[] = [
    {
      title: '✦ 应用至全局渲染器',
      onTap: () => this.viewModel.app.animateSpring({ previewMenuOpen: false, bannerOpen: true }, GlassMotion.open),
    },
    { title: '◈ 切换至晨雾浅色主题', onTap: () => { this.viewModel.app.onSelectNav(2); this.close(); } },
    { title: '× 关闭聚焦预览', color: '#FF453A', onTap: () => this.close() },
  ];

  onRender(): void {
    const { app, t, open, pickerIdx } = this.viewModel;
    const { isLight, primaryText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissPreviewMenu} placement="center" scrimColor="rgba(0,0,0,0.42)">
      {/* Preview card */}
      <LiquidGlass
        width={296}
        maxWidth="100%"
        height={160}
        marginBottom={14}
        borderRadius={28}
        glassBlurRadius={1.65}
        glassTint="rgba(175,82,222,0.34)"
        bevelWidth={24}
        refractStrength={24}
        rimIntensity={1.35}
        edrSpecularGain={2.0}
        materialFlags={activeMatFlags}
        flexDirection="column"
        justifyContent="center"
        padding={20}
      >
        <label value="✦ Tahoe 26 光线追踪预览" font={systemBoldFont(17)} color="#FFFFFF" height={24} marginBottom={8} />
        <label value="SwiftUI.contextMenu(menuItems:preview:)" font={systemFont(12)} color="rgba(255,255,255,0.88)" height={18} marginBottom={6} />
        <label value={`当前模式：${PICKER_MODES[pickerIdx]}`} font={systemBoldFont(13)} color="#5AC8FA" height={18} />
      </LiquidGlass>
      {/* Menu attached below it */}
      <LiquidGlass
        width={240}
        height={146}
        borderRadius={24}
        glassBlurRadius={2.0}
        glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
        bevelWidth={18}
        refractStrength={18}
        rimIntensity={1.2}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={10}
      >
        {this.rows.forEach((row, ri) => {
          <GlassPressable
            width="100%"
            height={38}
            borderRadius={12}
            marginBottom={ri < 2 ? 6 : 0}
            backgroundColor={isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)'}
            justifyContent="center"
            paddingLeft={14}
            onTap={row.onTap}
          >
            <label value={row.title} font={systemBoldFont(13)} color={row.color ?? primaryText} width={200} height={18} />
          </GlassPressable>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface NavDetailViewModel extends OverlayViewModel {
  pickerIdx: number;
  stepperVal: number;
}

/** Detail page pushed in from the right edge, with a back pill in its navigation bar. */
class NavDetailOverlay extends Component<NavDetailViewModel> {
  private onBack = (): void => {
    this.viewModel.app.animateSpring({ navDetailOpen: false }, GlassMotion.dismiss);
  };

  onRender(): void {
    const { t, open, pickerIdx, stepperVal } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    <LiquidGlass
      position="absolute"
      left={open ? 12 : 440}
      opacity={open ? 1 : 0}
      touchEnabled={open}
      top={56}
      width="94%"
      height={640}
      borderRadius={32}
      glassBlurRadius={2.2}
      glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,40,0.82)'}
      bevelWidth={22}
      refractStrength={20}
      rimIntensity={1.2}
      edrSpecularGain={1.7}
      materialFlags={activeMatFlags}
      flexDirection="column"
      padding={18}
    >
      <view flexDirection="row" alignItems="center" height={44} marginBottom={18}>
        <GlassPlatter
          light={isLight}
          width={86}
          height={40}
          borderRadius={20}
          justifyContent="center"
          alignItems="center"
          marginRight={12}
          onTap={this.onBack}
        >
          <label value="‹ 返回" font={systemBoldFont(14)} textAlign="center" color="#0A84FF" width={68} height={20} />
        </GlassPlatter>
        <label value="NavigationStack 详情" font={systemBoldFont(17)} color={primaryText} width={200} height={22} />
      </view>
      <label value="SwiftUI.NavigationStack 液态推入转场" font={systemBoldFont(15)} color={primaryText} height={22} marginBottom={6} />
      <label value="由 C++ VSync AppleSpring 驱动左右无级推入与弹性返回" font={systemFont(12)} color={subText} height={18} marginBottom={18} />
      {[
        { k: '图形后端', v: 'Vulkan 1.1 TBDR · WGSL SSOT' },
        { k: '弹簧引擎', v: 'C++ 解析 3 区间 AppleSpring' },
        { k: '刷新模式', v: PICKER_MODES[pickerIdx] },
        { k: '折射等级', v: `${stepperVal} / 10` },
        { k: '累计原生控件', v: '39 个 Apple SDK 实证交互组件' },
      ].forEach((item, idx) => {
        <view
          width="100%"
          height={48}
          borderRadius={16}
          marginBottom={idx < 4 ? 10 : 0}
          backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'}
          flexDirection="row"
          alignItems="center"
          justifyContent="space-between"
          paddingLeft={14}
          paddingRight={14}
        >
          <label value={item.k} font={systemFont(13)} color={subText} width={110} height={18} />
          <label value={item.v} font={systemBoldFont(13)} textAlign="right" color={primaryText} width={200} height={18} />
        </view>;
      })}
    </LiquidGlass>;
  }
}

interface DatePickerViewModel extends OverlayViewModel {
  selectedDay: number;
  /** Swatch the selected day is filled with. */
  colorIdx: number;
}

/** Month calendar; the selected day takes the accent swatch. */
class DatePickerOverlay extends Component<DatePickerViewModel> {
  // One handler per day of the month, by day number. Cells outside the month share a no-op.
  private readonly dayHandlers: Array<() => void> = [];

  onCreate(): void {
    this.dayHandlers[0] = () => {};
    for (let day = 1; day <= 31; day++) {
      this.dayHandlers[day] = () => this.viewModel.app.setState({ selectedDay: day });
    }
  }

  private onDone = (): void => {
    this.viewModel.app.animateSpring({ datePickerOpen: false }, GlassMotion.dismiss);
  };

  onRender(): void {
    const { app, t, open, selectedDay, colorIdx } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissDatePicker} placement="center" scrimColor="rgba(0,0,0,0.36)">
      <LiquidGlass
        width={316}
        maxWidth="100%"
        height={324}
        borderRadius={30}
        glassBlurRadius={2.1}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
        bevelWidth={22}
        refractStrength={20}
        rimIntensity={1.2}
        edrSpecularGain={1.7}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={18}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={28} marginBottom={12}>
          <label value={`2026 年 12 月 · ${selectedDay} 日`} font={systemBoldFont(16)} color={primaryText} width={200} height={22} />
          <GlassPressable
            width={54}
            height={28}
            borderRadius={14}
            backgroundColor="#0A84FF"
            justifyContent="center"
            alignItems="center"
            onTap={this.onDone}
          >
            <label value="完成" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={42} height={16} />
          </GlassPressable>
        </view>
        <view flexDirection="row" justifyContent="space-between" height={22} marginBottom={8}>
          {WEEKDAY_LABELS.forEach(wd => {
            <label value={wd} font={systemBoldFont(11)} textAlign="center" color={subText} width={38} height={18} />;
          })}
        </view>
        {CAL_WEEKS.forEach(wk => {
          <view flexDirection="row" justifyContent="space-between" height={40} marginBottom={4}>
            {wk.forEach(d => {
              const isSel = d === selectedDay;
              <GlassPressable
                width={38}
                height={38}
                borderRadius={19}
                backgroundColor={isSel ? SWATCH_COLORS[colorIdx].hex : 'rgba(0,0,0,0)'}
                justifyContent="center"
                alignItems="center"
                onTap={this.dayHandlers[d]}
              >
                <label
                  value={d > 0 ? `${d}` : ''}
                  font={isSel ? systemBoldFont(14) : systemFont(13)}
                  textAlign="center"
                  color={isSel ? '#FFFFFF' : primaryText}
                  width={34}
                  height={18}
                />
              </GlassPressable>;
            })}
          </view>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface PullMenuViewModel extends OverlayViewModel {
  menuChoice: string;
  badgeCount: number;
}

/** Pull-down menu of single-choice rows, with two buttons that change the unread badge. */
class PullMenuOverlay extends Component<PullMenuViewModel> {
  private readonly choiceHandlers = MENU_CHOICES.map(choice => () => {
    this.viewModel.app.animateSpring({ menuChoice: choice, pullMenuOpen: false }, GlassMotion.dismiss);
  });

  private onClearBadge = (): void => {
    this.viewModel.app.animateSpring({ badgeCount: 0, pullMenuOpen: false }, GlassMotion.dismiss);
  };

  private onAddBadge = (): void => {
    this.viewModel.app.setState({ badgeCount: this.viewModel.badgeCount + 1 });
  };

  onRender(): void {
    const { app, t, open, menuChoice, badgeCount } = this.viewModel;
    const { isLight, primaryText, subText, activeMatFlags } = t;
    <GlassOverlay open={open} onDismiss={app.onDismissPullMenu} placement="center" scrimColor="rgba(0,0,0,0.28)">
      <LiquidGlass
        width={264}
        borderRadius={26}
        glassBlurRadius={2.0}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
        bevelWidth={20}
        refractStrength={18}
        rimIntensity={1.2}
        materialFlags={activeMatFlags}
        flexDirection="column"
        padding={14}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24} marginBottom={10}>
          <label value="SwiftUI.Menu 声场选项" font={systemBoldFont(13)} color={subText} width={160} height={18} />
          <label value={`未读 ${badgeCount}`} font={systemBoldFont(12)} textAlign="right" color="#FF3B30" width={64} height={18} />
        </view>
        {MENU_CHOICES.forEach((mc, mi) => {
          const chosen = menuChoice === mc;
          <GlassPressable
            width="100%"
            height={40}
            borderRadius={12}
            marginBottom={6}
            backgroundColor={chosen ? 'rgba(10,132,255,0.22)' : (isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)')}
            flexDirection="row"
            alignItems="center"
            justifyContent="space-between"
            paddingLeft={12}
            paddingRight={12}
            onTap={this.choiceHandlers[mi]}
          >
            <label value={mc} font={chosen ? systemBoldFont(14) : systemFont(14)} color={primaryText} width={160} height={18} />
            <label value={chosen ? '✓' : ''} font={systemBoldFont(15)} textAlign="right" color="#0A84FF" width={24} height={18} />
          </GlassPressable>;
        })}
        <view flexDirection="row" height={36} marginTop={4}>
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={36}
            marginRight={6}
            borderRadius={14}
            backgroundColor="rgba(255,59,48,0.22)"
            justifyContent="center"
            alignItems="center"
            onTap={this.onClearBadge}
          >
            <label value="清零徽标" font={systemBoldFont(12)} textAlign="center" color="#FF453A" width={96} height={16} />
          </GlassPressable>
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={36}
            borderRadius={14}
            backgroundColor="rgba(10,132,255,0.24)"
            justifyContent="center"
            alignItems="center"
            onTap={this.onAddBadge}
          >
            <label value="徽标 +1" font={systemBoldFont(12)} textAlign="center" color="#0A84FF" width={96} height={16} />
          </GlassPressable>
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface UndoToastViewModel extends OverlayViewModel {
  message: string;
  /** Bottom of the dock; the toast floats above it. */
  dockBottom: number;
}

/** Toast capsule that rises above the dock with an undo button. */
class UndoToast extends Component<UndoToastViewModel> {
  onRender(): void {
    const { app, t, open, message, dockBottom } = this.viewModel;
    const { isLight, primaryText, activeMatFlags } = t;
    <LiquidGlass
      position="absolute"
      left="8%"
      bottom={open ? dockBottom + 64 : -72}
      width="84%"
      height={48}
      borderRadius={24}
      glassBlurRadius={2.0}
      glassTint={isLight ? 'rgba(255,255,255,0.88)' : 'rgba(22,26,42,0.86)'}
      bevelWidth={16}
      refractStrength={16}
      rimIntensity={1.2}
      materialFlags={activeMatFlags}
      flexDirection="row"
      alignItems="center"
      justifyContent="space-between"
      paddingLeft={16}
      paddingRight={10}
    >
      <label value={message || '操作已完成'} font={systemBoldFont(13)} color={primaryText} width={180} height={18} />
      <GlassPressable
        width={62}
        height={30}
        borderRadius={15}
        backgroundColor="#0A84FF"
        justifyContent="center"
        alignItems="center"
        onTap={app.onUndo}
      >
        <label value="撤销" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={16} />
      </GlassPressable>
    </LiquidGlass>;
  }
}

/**
 * Everything that floats above the page, on the compositor's overlay layer so that animating it
 * leaves the page and the wallpaper untouched. Each overlay stays mounted while closed, parked
 * off screen or transparent, so it can animate in and out.
 */
export function renderGlassOverlays(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  insets: LayoutInsets,
): void {
  <OpticalView
    compositorLayer="overlay"
    position="absolute"
    left={0}
    top={0}
    width="100%"
    height="100%"
  >
    <PopoverMenuOverlay app={app} t={t} open={s.menuOpen} />
    <MaterialSheet app={app} t={t} open={s.sheetOpen} glassMaterial={s.glassMaterial} bottomInset={insets.bottomInset} />
    <NotificationBanner app={app} t={t} open={s.bannerOpen} top={insets.bannerTop} />
    <AlertOverlay app={app} t={t} open={s.alertOpen} />
    <ActionSheetOverlay app={app} t={t} open={s.actionSheetOpen} bottomInset={insets.bottomInset} />
    <PreviewMenuOverlay app={app} t={t} open={s.previewMenuOpen} pickerIdx={s.pickerIdx} />
    <NavDetailOverlay app={app} t={t} open={s.navDetailOpen} pickerIdx={s.pickerIdx} stepperVal={s.stepperVal} />
    <DatePickerOverlay app={app} t={t} open={s.datePickerOpen} selectedDay={s.selectedDay} colorIdx={s.colorIdx} />
    <PullMenuOverlay app={app} t={t} open={s.pullMenuOpen} menuChoice={s.menuChoice} badgeCount={s.badgeCount} />
    <UndoToast app={app} t={t} open={s.undoToastOpen} message={s.undoToastMsg} dockBottom={insets.dockBottom} />
  </OpticalView>;
}
