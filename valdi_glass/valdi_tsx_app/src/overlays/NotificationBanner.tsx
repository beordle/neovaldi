import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { type } = GLASS_METRICS;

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
    const { panelTint, primaryText, secondaryText, positive, onPositive } = this.themeSource.resolve();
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
        borderRadius={pillRadius(BANNER_HEIGHT)}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="row"
        alignItems="center"
        paddingLeft={14}
        paddingRight={16}
        onTap={onDismiss}
      >
        <view width={36} height={36} borderRadius={pillRadius(36)} backgroundColor={positive} justifyContent="center" alignItems="center" marginRight={12}>
          <GlassIcon name="check" size={22} color={onPositive} />
        </view>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center">
          <label {...type.title} value="AirDrop · Liquid Glass 已就绪" color={primaryText} />
          <label {...type.caption} value="点击横幅由 C++ AppleSpring 弹性收起" color={secondaryText} />
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
