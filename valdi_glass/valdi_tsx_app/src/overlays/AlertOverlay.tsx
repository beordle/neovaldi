import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { radius, spacing, type } = GLASS_METRICS;

export interface AlertOverlayViewModel extends OverlayViewModel {
  /** What the confirm button does. */
  onConfirm: () => void;
}

/** Centered alert dialog with a cancel and a confirm button. */
export class AlertOverlay extends PresentedOverlay<AlertOverlayViewModel> {
  onRender(): void {
    const { open, onDismiss, onConfirm } = this.viewModel;
    const { panelTint, primaryText, secondaryText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={MODAL_SCRIM}>
      <LiquidGlass
        {...GlassMaterials.modal}
        width={300}
        maxWidth="100%"
        height={192}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        <label {...type.headline} value="应用 Liquid Glass 材质？" textAlign="center" color={primaryText} width={260} marginBottom={spacing.gap} />
        <label
          {...type.label}
          value="基于 macOS 26 QuartzCore 光学内核"
          textAlign="center"
          color={secondaryText}
          width={260}
        />
        <label
          {...type.label}
          value="C++ VSync 解析弹簧 · 60/120Hz 零降级"
          textAlign="center"
          color={secondaryText}
          width={260}
          marginBottom={spacing.panelPadding}
        />
        <layout flexDirection="row">
          <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={spacing.gap}>
            <GlassButton label="取消" onTap={onDismiss} />
          </layout>
          <layout flexGrow={1} flexShrink={1} flexBasis={0}>
            <GlassButton label="确认启用" role="prominent" onTap={onConfirm} />
          </layout>
        </layout>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
