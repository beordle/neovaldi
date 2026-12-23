import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DisplaySettingsSource, MAX_REFRACTION_LEVEL, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { OverlayViewModel, PresentedOverlay, SHEET_SCRIM } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Margin between the page and the sides of the screen. */
const SIDE_MARGIN = 12;
/** The page is no taller than this, however tall the screen. */
const MAX_HEIGHT = 640;

export interface NavDetailViewModel extends OverlayViewModel {
  /** Space kept free above and below the page, clear of system UI. */
  top: number;
  bottom: number;
}

/**
 * Detail page pushed in from the right edge, with a back pill in its navigation bar. It lists
 * what the wheel picker and the stepper have set.
 */
export class NavDetailOverlay extends PresentedOverlay<NavDetailViewModel> {
  private readonly settingsSource = new DisplaySettingsSource(this);

  onRender(): void {
    const { open, top, bottom, onDismiss } = this.viewModel;
    const { panelTint, primaryText, secondaryText, accentText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const { modeIndex, refractionLevel } = this.settingsSource.resolve();
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="right"
      scrimColor={SHEET_SCRIM}
      edgeInset={SIDE_MARGIN}
      transition="slide"
    >
      <LiquidGlass
        {...GlassMaterials.modal}
        opacity={open ? 1 : 0}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        alignSelf="stretch"
        maxHeight={MAX_HEIGHT}
        marginLeft={SIDE_MARGIN}
        marginTop={top}
        marginBottom={bottom}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        <view flexDirection="row" alignItems="center" height={height.control} marginBottom={spacing.panelPadding}>
          <GlassPlatter
            width={86}
            height={height.menuRow}
            borderRadius={pillRadius(height.menuRow)}
            flexDirection="row"
            justifyContent="center"
            alignItems="center"
            marginRight={spacing.cardGap}
            onTap={onDismiss}
          >
            <GlassIcon name="chevronLeft" size={14} color={accentText} marginRight={1} />
            <label {...type.title} value="返回" color={accentText} />
          </GlassPlatter>
          <label {...type.headline} value="NavigationStack 详情" color={primaryText} width={200} />
        </view>
        <label {...type.title} value="SwiftUI.NavigationStack 液态推入转场" color={primaryText} marginBottom={spacing.rowGap} />
        <label {...type.label} value="由 C++ VSync AppleSpring 驱动左右无级推入与弹性返回" color={secondaryText} marginBottom={spacing.panelPadding} />
        {[
          { k: '图形后端', v: 'Vulkan 1.1 TBDR · WGSL SSOT' },
          { k: '弹簧引擎', v: 'C++ 解析 3 区间 AppleSpring' },
          { k: '刷新模式', v: PICKER_MODES[modeIndex] },
          { k: '折射等级', v: `${refractionLevel} / ${MAX_REFRACTION_LEVEL}` },
          { k: '累计原生控件', v: '39 个 Apple SDK 实证交互组件' },
        ].forEach((item, idx) => {
          <GlassPlatter
            width="100%"
            height={height.control}
            borderRadius={radius.row}
            marginBottom={idx < 4 ? spacing.gap : 0}
            flexDirection="row"
            alignItems="center"
            justifyContent="space-between"
            paddingLeft={spacing.tilePadding}
            paddingRight={spacing.tilePadding}
          >
            <label {...type.body} value={item.k} color={secondaryText} width={110} />
            <label {...type.bodyStrong} value={item.v} textAlign="right" color={primaryText} width={200} />
          </GlassPlatter>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
