import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

export interface AlertOverlayViewModel extends OverlayViewModel {
  /** What the confirm button does. */
  onConfirm: () => void;
}

/** Centered alert dialog with a cancel and a confirm button. */
export class AlertOverlay extends PresentedOverlay<AlertOverlayViewModel> {
  onRender(): void {
    const { open, onDismiss, onConfirm } = this.viewModel;
    const { isLight, primaryText, secondaryText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor="rgba(0,0,0,0.32)">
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
          color={secondaryText}
          width={260}
          height={18}
        />
        <label
          value="C++ VSync 解析弹簧 · 60/120Hz 零降级"
          font={systemFont(12)}
          textAlign="center"
          color={secondaryText}
          width={260}
          height={18}
          marginBottom={20}
        />
        <layout flexDirection="row">
          <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}>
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
