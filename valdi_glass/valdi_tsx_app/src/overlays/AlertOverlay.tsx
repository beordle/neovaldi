import { GlassAction } from 'glass_kit/src/GlassAction';
import { GlassAlert } from 'glass_kit/src/GlassAlert';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

/** The height the dialog is given on the page: 20 points more than its content. */
const ALERT_HEIGHT = 192;

const MESSAGE = ['基于 macOS 26 QuartzCore 光学内核', 'C++ VSync 解析弹簧 · 60/120Hz 零降级'];

export interface AlertOverlayViewModel extends OverlayViewModel {
  /** What the confirm button does. */
  onConfirm: () => void;
}

/** The gallery's alert: the kit's dialog asking whether to apply the material, in the material the visitor chose. */
export class AlertOverlay extends PresentedOverlay<AlertOverlayViewModel> {
  private readonly actions: GlassAction[] = [
    { title: '取消', onTap: () => this.viewModel.onDismiss() },
    { title: '确认启用', role: 'accent', onTap: () => this.viewModel.onConfirm() },
  ];

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    <GlassAlert
      open={open}
      onDismiss={onDismiss}
      title="应用 Liquid Glass 材质？"
      message={MESSAGE}
      actions={this.actions}
      height={ALERT_HEIGHT}
      glassMaterial={this.opticsSource.resolve().activeMaterial}
    />;
  }
}
