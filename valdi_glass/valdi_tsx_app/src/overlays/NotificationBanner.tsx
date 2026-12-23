import { GlassBanner } from 'glass_kit/src/GlassBanner';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

export interface NotificationBannerViewModel extends OverlayViewModel {
  /** Top of the banner while showing, clear of system UI. */
  top: number;
}

/** The gallery's banner: the kit's, saying the glass is ready, in the material the visitor chose. */
export class NotificationBanner extends PresentedOverlay<NotificationBannerViewModel> {
  onRender(): void {
    const { open, top, onDismiss } = this.viewModel;
    <GlassBanner
      open={open}
      onDismiss={onDismiss}
      top={top}
      icon="check"
      role="positive"
      title="AirDrop · Liquid Glass 已就绪"
      message="点击横幅由 C++ AppleSpring 弹性收起"
      glassMaterial={this.opticsSource.resolve().activeMaterial}
    />;
  }
}
