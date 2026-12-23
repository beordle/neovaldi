import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const BANNER_HEIGHT = 64;
/** How far beyond the screen edge the closed banner travels, past its own height. */
const BANNER_PARKED_MARGIN = 32;

export interface NotificationBannerViewModel extends OverlayViewModel {
  /** Top of the banner while showing, clear of system UI. */
  top: number;
}

/** Banner that drops in from above the screen, beside whatever else is showing; a tap sends it back. */
export class NotificationBanner extends PresentedOverlay<NotificationBannerViewModel> {
  onRender(): void {
    const { open, top, onDismiss } = this.viewModel;
    const { isLight, primaryText, secondaryText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay
      open={open}
      placement="top"
      modal={false}
      edgeInset={top}
      transition="slide"
      travel={BANNER_HEIGHT + top + BANNER_PARKED_MARGIN}
    >
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="92%"
        height={BANNER_HEIGHT}
        borderRadius={BANNER_HEIGHT / 2}
        glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,38,0.80)'}
        glassMaterial={activeMaterial}
        flexDirection="row"
        alignItems="center"
        paddingLeft={14}
        paddingRight={16}
        onTap={onDismiss}
      >
        <view width={36} height={36} borderRadius={18} backgroundColor="#30D158" justifyContent="center" alignItems="center" marginRight={12}>
          <GlassIcon name="check" size={22} color="#FFFFFF" />
        </view>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={38} justifyContent="center">
          <label value="AirDrop · Liquid Glass 已就绪" font={systemBoldFont(14)} color={primaryText} height={19} />
          <label value="点击横幅由 C++ AppleSpring 弹性收起" font={systemFont(11)} color={secondaryText} height={16} />
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
