import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { CUSTOM_THEME_LABEL, GALLERY_THEMES } from '../theme/themes';
import { TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

/**
 * The wallpaper, on the compositor's background layer. That layer is cached and redrawn only
 * when the theme changes.
 */
export function renderBackgroundLayer(theme: GlassTheme): void {
  <MeshGradient
    compositorLayer="background"
    position="absolute"
    left={0}
    top={0}
    width="100%"
    height="100%"
    meshColors={theme.wallpaper}
  />;
}

const THEME_LABELS = [...GALLERY_THEMES.map(item => item.shortLabel), CUSTOM_THEME_LABEL];

/** Page header: title, the blur switch, and the wallpaper theme selector. */
export function renderHeaderAndSegmented(s: TahoeGlassState, app: TahoeGlassController, t: ThemeTokens): void {
  const { primaryText, subText } = t;
  <layout flexDirection="row" alignItems="center" height={40} marginBottom={8}>
    <layout flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center" marginRight={12}>
      <label value="Liquid Glass" font={systemBoldFont(22)} color={primaryText} height={26} />
      <label value="macOS Tahoe · iOS 26 Design" font={systemFont(11)} color={subText} height={14} />
    </layout>
    <GlassToggle value={s.toggleOn} onChange={app.onChangeSwitch} accessibilityLabel="玻璃模糊" />
  </layout>;
  <layout marginBottom={10}>
    <GlassSegmentedControl labels={THEME_LABELS} selectedIndex={s.themeIndex} onChange={app.onSelectTheme} />
  </layout>;
}
