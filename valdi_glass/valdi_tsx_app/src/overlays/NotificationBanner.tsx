import { GlassBanner } from 'glass_kit/src/GlassBanner';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

export interface NotificationBannerViewModel extends OverlayViewModel {
  /** Top of the banner while showing, clear of system UI. */
  top: number;
  /** What it reports. */
  title: string;
}

/** The gallery's banner: the kit's, saying what was done, in the material the visitor chose. */
export class NotificationBanner extends PresentedOverlay<NotificationBannerViewModel> {
  onRender(): void {
    const { open, top, title, onDismiss } = this.viewModel;
    <GlassBanner
      open={open}
      onDismiss={onDismiss}
      top={top}
      icon="check"
      role="positive"
      title={title}
      message="点一下或向上轻扫收起"
      glassMaterial={this.opticsSource.resolve().activeMaterial}
    />;
  }
}
