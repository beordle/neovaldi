import { GlassButton } from 'glass_kit/src/GlassButton';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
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
  OverlayId,
  PICKER_MODES,
  SWATCH_COLORS,
  TahoeGlassController,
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

/** Base of the overlays the gallery presents one at a time. */
abstract class PresentedOverlay<ViewModel extends OverlayViewModel> extends Component<ViewModel> {
  /** Dismisses this overlay: the handler of a close button, and of a tap outside a `GlassOverlay`. */
  protected readonly dismiss = (): void => {
    this.viewModel.app.dismiss();
  };
}

/** A menu row: its title, the theme colour of its text if not the default, and what a tap does. */
interface MenuRow {
  /** Drawn before the title. */
  icon?: GlassIconName;
  title: string;
  role?: 'accent' | 'destructive';
  onTap: () => void;
}

/** Popover menu anchored under the card that opens it. */
class PopoverMenuOverlay extends PresentedOverlay<OverlayViewModel> {
  private readonly rows: MenuRow[] = [
    { icon: 'sparkle', title: '切换至极光主题', onTap: () => { this.viewModel.app.onSelectTheme(0); this.dismiss(); } },
    { icon: 'moon',    title: '切换至暗夜主题', onTap: () => { this.viewModel.app.onSelectTheme(1); this.dismiss(); } },
    { icon: 'layers',  title: '打开材质实验室', onTap: () => this.viewModel.app.present('sheet') },
    { icon: 'close',   title: '关闭浮层菜单',   onTap: this.dismiss },
  ];

  onRender(): void {
    const { t, open } = this.viewModel;
    const { isLight, primaryText, activeMaterial } = t;
    const { destructive } = t.theme;
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="free">
      <LiquidGlass
        {...GlassMaterials.sheet}
        position="absolute"
        right={20}
        top={358}
        width={216}
        height={176}
        borderRadius={24}
        glassTint={isLight ? 'rgba(255,255,255,0.72)' : 'rgba(24,28,44,0.62)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={10}
      >
        {this.rows.forEach((row, ri) => {
          <GlassPressable
            width="100%"
            height={36}
            borderRadius={12}
            marginBottom={ri < 3 ? 4 : 0}
            backgroundColor={ri === 3 ? withAlpha(destructive, 0.22) : (isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)')}
            flexDirection="row"
            alignItems="center"
            paddingLeft={12}
            onTap={row.onTap}
          >
            {row.icon !== undefined ? (
              <GlassIcon name={row.icon} size={16} color={ri === 3 ? destructive : primaryText} marginRight={5} />
            ) : undefined}
            <label value={row.title} font={systemBoldFont(13)} color={ri === 3 ? destructive : primaryText} height={18} />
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
    if (dismiss) {
      this.viewModel.app.dismiss(GlassMotion.settle);
    }
    this.animate(GlassMotion.settle, () => {
      this.setState({ dragY: 0 });
    });
  };

  private onDone = (): void => {
    this.viewModel.app.dismiss(GlassMotion.settle);
  };

  onRender(): void {
    const { t, open, glassMaterial, bottomInset } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    const { dragY } = this.state;
    const progress = open ? Math.max(0, Math.min(1, 1 - dragY / SHEET_HEIGHT)) : 0;
    <LiquidGlass
      {...GlassMaterials.sheet}
      position="absolute"
      left={12}
      right={12}
      bottom={open ? -dragY : -SHEET_HEIGHT - bottomInset - SHEET_PARKED_MARGIN}
      height={SHEET_HEIGHT + bottomInset}
      borderRadius={30}
      glassBlurRadius={Math.max(0.15, 1.85 * progress)}
      glassTint={isLight ? 'rgba(255,255,255,0.58)' : 'rgba(22,26,42,0.44)'}
      refractStrength={20 * progress}
      glassMaterial={activeMaterial}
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
          onTap={this.onDone}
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
                ? t.theme.accent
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
              color={glassMaterial === mi ? t.theme.onAccent : primaryText}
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
    const { isLight, primaryText, subText, activeMaterial } = t;
    <LiquidGlass
      {...GlassMaterials.sheet}
      position="absolute"
      left="4%"
      top={open ? top : -96}
      width="92%"
      height={64}
      borderRadius={32}
      glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,38,0.80)'}
      glassMaterial={activeMaterial}
      flexDirection="row"
      alignItems="center"
      paddingLeft={14}
      paddingRight={16}
      onTap={this.onTap}
    >
      <view width={36} height={36} borderRadius={18} backgroundColor="#30D158" justifyContent="center" alignItems="center" marginRight={12}>
        <GlassIcon name="check" size={22} color="#FFFFFF" />
      </view>
      <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={38} justifyContent="center">
        <label value="AirDrop · Liquid Glass 已就绪" font={systemBoldFont(14)} color={primaryText} height={19} />
        <label value="点击横幅由 C++ AppleSpring 弹性收起" font={systemFont(11)} color={subText} height={16} />
      </view>
    </LiquidGlass>;
  }
}

/** Centered alert dialog with a cancel and a confirm button. */
class AlertOverlay extends PresentedOverlay<OverlayViewModel> {
  onRender(): void {
    const { app, t, open } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="center" scrimColor="rgba(0,0,0,0.32)">
      <LiquidGlass
        {...GlassMaterials.modal}
        width={300}
        maxWidth="100%"
        height={196}
        borderRadius={30}
        glassTint={isLight ? 'rgba(255,255,255,0.76)' : 'rgba(26,30,48,0.66)'}
        glassMaterial={activeMaterial}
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
            <GlassButton label="取消" onTap={this.dismiss} />
          </layout>
          <layout flexGrow={1} flexShrink={1} flexBasis={0}>
            <GlassButton label="确认启用" role="prominent" onTap={app.showBanner} />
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
class ActionSheetOverlay extends PresentedOverlay<ActionSheetViewModel> {
  private readonly actions: MenuRow[] = [
    {
      title: '导出 4K 无损光学快照',
      role: 'accent',
      onTap: () => this.viewModel.app.showBanner(),
    },
    {
      title: '切换至 Faceted Crystal 晶体',
      onTap: () => {
        this.dismiss();
        this.viewModel.app.animateSpring({ glassMaterial: 1 }, GlassMotion.dismiss);
      },
    },
    {
      title: '重置全部光学参数',
      role: 'destructive',
      onTap: () => this.viewModel.app.onResetOptics(),
    },
  ];

  onRender(): void {
    const { t, open, bottomInset } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="bottom" scrimColor="rgba(0,0,0,0.34)" edgeInset={24 + bottomInset}>
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="92%"
        height={208}
        marginBottom={10}
        borderRadius={28}
        glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
        glassMaterial={activeMaterial}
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
            <label value={act.title} font={systemBoldFont(15)} textAlign="center" color={act.role ? t.theme[act.role] : primaryText} width={260} height={20} />
          </GlassPressable>;
        })}
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.menu}
        width="92%"
        height={54}
        borderRadius={27}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(32,36,56,0.82)'}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        onTap={this.dismiss}
      >
        <label value="取消" font={systemBoldFont(16)} textAlign="center" color={t.theme.accent} width={120} height={22} />
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface PreviewMenuViewModel extends OverlayViewModel {
  pickerIdx: number;
}

/** Context menu with a preview card lifted above it. */
class PreviewMenuOverlay extends PresentedOverlay<PreviewMenuViewModel> {
  private readonly rows: MenuRow[] = [
    { icon: 'sparkle', title: '应用至全局渲染器', onTap: () => this.viewModel.app.showBanner() },
    { icon: 'layers', title: '切换至晨雾浅色主题', onTap: () => { this.viewModel.app.onSelectTheme(2); this.dismiss(); } },
    { icon: 'close', title: '关闭聚焦预览', role: 'destructive', onTap: this.dismiss },
  ];

  onRender(): void {
    const { t, open, pickerIdx } = this.viewModel;
    const { isLight, primaryText, activeMaterial } = t;
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="center" scrimColor="rgba(0,0,0,0.42)">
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
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={20}
      >
        <layout flexDirection="row" alignItems="center" height={24} marginBottom={8}>
          <GlassIcon name="sparkle" size={20} color="#FFFFFF" marginRight={5} />
          <label value="Tahoe 26 光线追踪预览" font={systemBoldFont(17)} color="#FFFFFF" height={24} />
        </layout>
        <label value="SwiftUI.contextMenu(menuItems:preview:)" font={systemFont(12)} color="rgba(255,255,255,0.88)" height={18} marginBottom={6} />
        <label value={`当前模式：${PICKER_MODES[pickerIdx]}`} font={systemBoldFont(13)} color="#5AC8FA" height={18} />
      </LiquidGlass>
      {/* Menu attached below it */}
      <LiquidGlass
        {...GlassMaterials.menu}
        width={240}
        height={146}
        borderRadius={24}
        glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
        glassMaterial={activeMaterial}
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
            flexDirection="row"
            alignItems="center"
            paddingLeft={14}
            onTap={row.onTap}
          >
            {row.icon !== undefined ? (
              <GlassIcon name={row.icon} size={16} color={row.role ? t.theme[row.role] : primaryText} marginRight={5} />
            ) : undefined}
            <label value={row.title} font={systemBoldFont(13)} color={row.role ? t.theme[row.role] : primaryText} height={18} />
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
class NavDetailOverlay extends PresentedOverlay<NavDetailViewModel> {
  onRender(): void {
    const { t, open, pickerIdx, stepperVal } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    <LiquidGlass
      {...GlassMaterials.modal}
      position="absolute"
      left={open ? 12 : 440}
      opacity={open ? 1 : 0}
      touchEnabled={open}
      top={56}
      width="94%"
      height={640}
      borderRadius={32}
      glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,40,0.82)'}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={18}
    >
      <view flexDirection="row" alignItems="center" height={44} marginBottom={18}>
        <GlassPlatter
          width={86}
          height={40}
          borderRadius={20}
          flexDirection="row"
          justifyContent="center"
          alignItems="center"
          marginRight={12}
          onTap={this.dismiss}
        >
          <GlassIcon name="chevronLeft" size={14} color={t.theme.accent} marginRight={1} />
          <label value="返回" font={systemBoldFont(14)} color={t.theme.accent} height={20} />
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
class DatePickerOverlay extends PresentedOverlay<DatePickerViewModel> {
  // One handler per day of the month, by day number.
  private readonly dayHandlers: Array<() => void> = [];

  onCreate(): void {
    for (let day = 1; day <= 31; day++) {
      this.dayHandlers[day] = () => this.viewModel.app.setState({ selectedDay: day });
    }
  }

  onRender(): void {
    const { t, open, selectedDay, colorIdx } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="center" scrimColor="rgba(0,0,0,0.36)">
      <LiquidGlass
        {...GlassMaterials.modal}
        width={316}
        maxWidth="100%"
        height={324}
        borderRadius={30}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={18}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={28} marginBottom={12}>
          <label value={`2026 年 12 月 · ${selectedDay} 日`} font={systemBoldFont(16)} color={primaryText} width={200} height={22} />
          <GlassPressable
            width={54}
            height={28}
            borderRadius={14}
            backgroundColor={t.theme.accent}
            justifyContent="center"
            alignItems="center"
            onTap={this.dismiss}
          >
            <label value="完成" font={systemBoldFont(12)} textAlign="center" color={t.theme.onAccent} width={42} height={16} />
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
              if (d === 0) {
                // A cell outside the month only keeps the days in their columns.
                <view width={38} height={38} />;
                return;
              }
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
                  value={`${d}`}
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
class PullMenuOverlay extends PresentedOverlay<PullMenuViewModel> {
  private readonly choiceHandlers = MENU_CHOICES.map(choice => () => {
    this.dismiss();
    this.viewModel.app.animateSpring({ menuChoice: choice }, GlassMotion.dismiss);
  });

  private onClearBadge = (): void => {
    this.dismiss();
    this.viewModel.app.animateSpring({ badgeCount: 0 }, GlassMotion.dismiss);
  };

  private onAddBadge = (): void => {
    this.viewModel.app.setState({ badgeCount: this.viewModel.badgeCount + 1 });
  };

  onRender(): void {
    const { t, open, menuChoice, badgeCount } = this.viewModel;
    const { isLight, primaryText, subText, activeMaterial } = t;
    const { accent, destructive } = t.theme;
    const chosenFill = withAlpha(accent, 0.22);
    <GlassOverlay open={open} onDismiss={this.dismiss} placement="center" scrimColor="rgba(0,0,0,0.28)">
      <LiquidGlass
        {...GlassMaterials.menu}
        width={264}
        borderRadius={26}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={14}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24} marginBottom={10}>
          <label value="SwiftUI.Menu 声场选项" font={systemBoldFont(13)} color={subText} width={160} height={18} />
          <label value={`未读 ${badgeCount}`} font={systemBoldFont(12)} textAlign="right" color={destructive} width={64} height={18} />
        </view>
        {MENU_CHOICES.forEach((mc, mi) => {
          const chosen = menuChoice === mc;
          <GlassPressable
            width="100%"
            height={40}
            borderRadius={12}
            marginBottom={6}
            backgroundColor={chosen ? chosenFill : (isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)')}
            flexDirection="row"
            alignItems="center"
            justifyContent="space-between"
            paddingLeft={12}
            paddingRight={12}
            onTap={this.choiceHandlers[mi]}
          >
            <label value={mc} font={chosen ? systemBoldFont(14) : systemFont(14)} color={primaryText} width={160} height={18} />
            {chosen ? <GlassIcon name="check" size={18} color={accent} /> : undefined}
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
            backgroundColor={withAlpha(destructive, 0.22)}
            justifyContent="center"
            alignItems="center"
            onTap={this.onClearBadge}
          >
            <label value="清零徽标" font={systemBoldFont(12)} textAlign="center" color={destructive} width={96} height={16} />
          </GlassPressable>
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={36}
            borderRadius={14}
            backgroundColor={withAlpha(accent, 0.24)}
            justifyContent="center"
            alignItems="center"
            onTap={this.onAddBadge}
          >
            <label value="徽标 +1" font={systemBoldFont(12)} textAlign="center" color={accent} width={96} height={16} />
          </GlassPressable>
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}

interface UndoToastViewModel extends OverlayViewModel {
  message: string;
  /** Whether what the toast reports can be undone; the undo button shows only then. */
  canUndo: boolean;
  /** Bottom of the dock; the toast floats above it. */
  dockBottom: number;
}

/** Toast capsule that rises above the dock, with an undo button when there is something to undo. */
class UndoToast extends Component<UndoToastViewModel> {
  onRender(): void {
    const { app, t, open, message, canUndo, dockBottom } = this.viewModel;
    const { isLight, primaryText, activeMaterial } = t;
    <LiquidGlass
      {...GlassMaterials.menu}
      position="absolute"
      left="8%"
      bottom={open ? dockBottom + 64 : -72}
      width="84%"
      height={48}
      borderRadius={24}
      glassTint={isLight ? 'rgba(255,255,255,0.88)' : 'rgba(22,26,42,0.86)'}
      glassMaterial={activeMaterial}
      flexDirection="row"
      alignItems="center"
      justifyContent="space-between"
      paddingLeft={16}
      paddingRight={10}
    >
      <label value={message || '操作已完成'} font={systemBoldFont(13)} color={primaryText} width={180} height={18} />
      {canUndo ? (
        <GlassPressable
          width={62}
          height={30}
          borderRadius={15}
          backgroundColor={t.theme.accent}
          justifyContent="center"
          alignItems="center"
          onTap={app.onUndo}
        >
          <label value="撤销" font={systemBoldFont(12)} textAlign="center" color={t.theme.onAccent} width={48} height={16} />
        </GlassPressable>
      ) : undefined}
    </LiquidGlass>;
  }
}

export interface GalleryOverlaysViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  insets: LayoutInsets;
  /** The overlay taking the screen, if any. */
  presented?: OverlayId;
  bannerOpen: boolean;
  undoToastOpen: boolean;
  undoToastMsg: string;
  undoToastCanUndo: boolean;
  glassMaterial: number;
  pickerIdx: number;
  stepperVal: number;
  selectedDay: number;
  colorIdx: number;
  menuChoice: string;
  badgeCount: number;
}

/**
 * Everything that floats above the page, on the compositor's overlay layer so that animating it
 * leaves the page and the wallpaper untouched. At most one of the presented overlays shows at a
 * time; the banner and the undo toast come and go beside it. Each stays mounted while closed,
 * parked off screen or transparent, so it can animate in and out.
 */
export class GalleryOverlays extends Component<GalleryOverlaysViewModel> {
  onRender(): void {
    const vm = this.viewModel;
    const { app, t, insets, presented } = vm;
    <OpticalView
      compositorLayer="overlay"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
    >
      <PopoverMenuOverlay app={app} t={t} open={presented === 'menu'} />
      <MaterialSheet app={app} t={t} open={presented === 'sheet'} glassMaterial={vm.glassMaterial} bottomInset={insets.bottomInset} />
      <NotificationBanner app={app} t={t} open={vm.bannerOpen} top={insets.bannerTop} />
      <AlertOverlay app={app} t={t} open={presented === 'alert'} />
      <ActionSheetOverlay app={app} t={t} open={presented === 'actionSheet'} bottomInset={insets.bottomInset} />
      <PreviewMenuOverlay app={app} t={t} open={presented === 'previewMenu'} pickerIdx={vm.pickerIdx} />
      <NavDetailOverlay app={app} t={t} open={presented === 'navDetail'} pickerIdx={vm.pickerIdx} stepperVal={vm.stepperVal} />
      <DatePickerOverlay app={app} t={t} open={presented === 'datePicker'} selectedDay={vm.selectedDay} colorIdx={vm.colorIdx} />
      <PullMenuOverlay app={app} t={t} open={presented === 'pullMenu'} menuChoice={vm.menuChoice} badgeCount={vm.badgeCount} />
      <UndoToast app={app} t={t} open={vm.undoToastOpen} message={vm.undoToastMsg} canUndo={vm.undoToastCanUndo} dockBottom={insets.dockBottom} />
    </OpticalView>;
  }
}
