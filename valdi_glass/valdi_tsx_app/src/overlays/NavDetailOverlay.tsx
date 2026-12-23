import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DisplaySettingsSource, MAX_REFRACTION_LEVEL, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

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
    const { isLight, primaryText, secondaryText, accent } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const { modeIndex, refractionLevel } = this.settingsSource.resolve();
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="right"
      scrimColor="rgba(0,0,0,0.24)"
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
            onTap={onDismiss}
          >
            <GlassIcon name="chevronLeft" size={14} color={accent} marginRight={1} />
            <label value="返回" font={systemBoldFont(14)} color={accent} height={20} />
          </GlassPlatter>
          <label value="NavigationStack 详情" font={systemBoldFont(17)} color={primaryText} width={200} height={22} />
        </view>
        <label value="SwiftUI.NavigationStack 液态推入转场" font={systemBoldFont(15)} color={primaryText} height={22} marginBottom={6} />
        <label value="由 C++ VSync AppleSpring 驱动左右无级推入与弹性返回" font={systemFont(12)} color={secondaryText} height={18} marginBottom={18} />
        {[
          { k: '图形后端', v: 'Vulkan 1.1 TBDR · WGSL SSOT' },
          { k: '弹簧引擎', v: 'C++ 解析 3 区间 AppleSpring' },
          { k: '刷新模式', v: PICKER_MODES[modeIndex] },
          { k: '折射等级', v: `${refractionLevel} / ${MAX_REFRACTION_LEVEL}` },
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
            <label value={item.k} font={systemFont(13)} color={secondaryText} width={110} height={18} />
            <label value={item.v} font={systemBoldFont(13)} textAlign="right" color={primaryText} width={200} height={18} />
          </view>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
