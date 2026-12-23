import { GlassAction } from 'glass_kit/src/GlassAction';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DisplaySettingsSource, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Index in `GALLERY_THEMES` of the light theme the menu's second row switches to. */
const LIGHT_THEME_INDEX = 2;

export interface PreviewMenuViewModel extends OverlayViewModel {
  /** What the "apply" row does. */
  onApply: () => void;
  onSelectTheme: (index: number) => void;
}

/** Context menu with a preview card lifted above it; the card names the mode the wheel picker has picked. */
export class PreviewMenuOverlay extends PresentedOverlay<PreviewMenuViewModel> {
  private readonly settingsSource = new DisplaySettingsSource(this);

  private readonly rows: GlassAction[] = [
    { icon: 'sparkle', title: '应用至全局渲染器', onTap: () => this.viewModel.onApply() },
    {
      icon: 'layers',
      title: '切换至晨雾浅色主题',
      onTap: () => {
        this.viewModel.onSelectTheme(LIGHT_THEME_INDEX);
        this.viewModel.onDismiss();
      },
    },
    { icon: 'close', title: '关闭聚焦预览', role: 'destructive', onTap: () => this.viewModel.onDismiss() },
  ];

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { panelTint, primaryText, secondaryText, accentText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    const { modeIndex } = this.settingsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={theme.modalScrim}>
      {/* Preview card */}
      <LiquidGlass
        width={296}
        maxWidth="100%"
        height={160}
        marginBottom={spacing.cardGap}
        borderRadius={radius.panel}
        glassBlurRadius={1.65}
        glassTint={panelTint}
        bevelWidth={24}
        refractStrength={24}
        rimIntensity={1.35}
        edrSpecularGain={2.0}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={spacing.panelPadding}
      >
        <layout flexDirection="row" alignItems="center" height={type.headline.height} marginBottom={spacing.gap}>
          <GlassIcon name="sparkle" size={20} color={primaryText} marginRight={5} />
          <label {...type.headline} value="Tahoe 26 光线追踪预览" color={primaryText} />
        </layout>
        <label {...type.label} value="SwiftUI.contextMenu(menuItems:preview:)" color={secondaryText} marginBottom={6} />
        <label {...type.bodyStrong} value={`当前模式：${PICKER_MODES[modeIndex]}`} color={accentText} />
      </LiquidGlass>
      {/* Menu attached below it */}
      <LiquidGlass
        {...GlassMaterials.menu}
        width={240}
        height={spacing.menuPadding * 2 + height.menuRow * this.rows.length + spacing.rowGap * (this.rows.length - 1)}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        {this.rows.forEach((row, ri) => {
          <GlassMenuRow
            icon={row.icon}
            title={row.title}
            role={row.role}
            divided={ri < this.rows.length - 1}
            marginBottom={ri < this.rows.length - 1 ? spacing.rowGap : 0}
            onTap={row.onTap}
          />;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
