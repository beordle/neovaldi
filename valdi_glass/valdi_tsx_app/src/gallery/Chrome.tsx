import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { NAV_ITEMS, TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

/**
 * The wallpaper, on the compositor's background layer. That layer is cached and redrawn only
 * when the preset changes.
 */
export function renderBackgroundLayer(meshPreset: TahoeGlassState['meshPreset']): void {
  <MeshGradient
    compositorLayer="background"
    position="absolute"
    left={0}
    top={0}
    width="100%"
    height="100%"
    meshPreset={meshPreset}
  />;
}

const NAV_LABELS = NAV_ITEMS.map(item => item.shortLabel);

/** Page header: title, the blur switch, and the wallpaper theme selector. */
export function renderHeaderAndSegmented(s: TahoeGlassState, app: TahoeGlassController, t: ThemeTokens): void {
  const { theme, primaryText, subText } = t;
  <layout flexDirection="row" alignItems="center" height={40} marginBottom={8}>
    <layout flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center" marginRight={12}>
      <label value="Liquid Glass" font={systemBoldFont(22)} color={primaryText} height={26} />
      <label value="macOS Tahoe · iOS 26 Design" font={systemFont(11)} color={subText} height={14} />
    </layout>
    <GlassToggle value={s.toggleOn} onChange={app.onChangeSwitch} theme={theme} accessibilityLabel="玻璃模糊" />
  </layout>;
  <layout marginBottom={10}>
    <GlassSegmentedControl labels={NAV_LABELS} selectedIndex={s.activeNav} onChange={app.onSelectNav} theme={theme} />
  </layout>;
}
