import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DisplaySettingsSource, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { MenuRow, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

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

  private readonly rows: MenuRow[] = [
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
    const { isLight, primaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    const { modeIndex } = this.settingsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor="rgba(0,0,0,0.42)">
      {/* Preview card */}
      <LiquidGlass
        width={296}
        maxWidth="100%"
        height={160}
        marginBottom={14}
        borderRadius={28}
        glassBlurRadius={1.65}
        glassTint="rgba(175,82,222,0.34)"
        bevelWidth={24}
        refractStrength={24}
        rimIntensity={1.35}
        edrSpecularGain={2.0}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={20}
      >
        <layout flexDirection="row" alignItems="center" height={24} marginBottom={8}>
          <GlassIcon name="sparkle" size={20} color="#FFFFFF" marginRight={5} />
          <label value="Tahoe 26 光线追踪预览" font={systemBoldFont(17)} color="#FFFFFF" height={24} />
        </layout>
        <label value="SwiftUI.contextMenu(menuItems:preview:)" font={systemFont(12)} color="rgba(255,255,255,0.88)" height={18} marginBottom={6} />
        <label value={`当前模式：${PICKER_MODES[modeIndex]}`} font={systemBoldFont(13)} color="#5AC8FA" height={18} />
      </LiquidGlass>
      {/* Menu attached below it */}
      <LiquidGlass
        {...GlassMaterials.menu}
        width={240}
        height={146}
        borderRadius={24}
        glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={10}
      >
        {this.rows.forEach((row, ri) => {
          <GlassPressable
            width="100%"
            height={38}
            borderRadius={12}
            marginBottom={ri < 2 ? 6 : 0}
            backgroundColor={isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)'}
            flexDirection="row"
            alignItems="center"
            paddingLeft={14}
            onTap={row.onTap}
          >
            {row.icon !== undefined ? (
              <GlassIcon name={row.icon} size={16} color={row.role ? theme[row.role] : primaryText} marginRight={5} />
            ) : undefined}
            <label value={row.title} font={systemBoldFont(13)} color={row.role ? theme[row.role] : primaryText} height={18} />
          </GlassPressable>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
