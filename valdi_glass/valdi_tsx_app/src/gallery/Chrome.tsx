import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ThemeSelectionSource } from '../stores/ThemeSelectionStore';
import { GalleryOpticsSource } from '../theme/GalleryOptics';
import { CUSTOM_THEME_LABEL, GALLERY_THEMES } from '../theme/themes';

const { spacing, type } = GLASS_METRICS;

/**
 * The theme's wallpaper, on the compositor's background layer. That layer is cached and redrawn
 * only when the theme changes.
 */
export class GalleryWallpaper extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    <MeshGradient
      compositorLayer="background"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      meshColors={this.themeSource.resolve().wallpaper}
    />;
  }
}

/** Height of the title row of the header. */
const TITLE_ROW_HEIGHT = 40;
/** What the header takes of a page, with the gap under it: the title row and the theme selector. */
export const GALLERY_HEADER_HEIGHT = TITLE_ROW_HEIGHT + spacing.gap + GLASS_METRICS.height.menuRow + spacing.cardGap;

const THEME_LABELS = [...GALLERY_THEMES.map(item => item.shortLabel), CUSTOM_THEME_LABEL];

export interface GalleryHeaderViewModel {
  onSelectTheme: (index: number) => void;
}

/** Page header: title, the blur switch, and the wallpaper theme selector. */
export class GalleryHeader extends Component<GalleryHeaderViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);
  private readonly themeSelectionSource = new ThemeSelectionSource(this);

  private onChangeBlur = (value: boolean): void => {
    this.opticsSource.store?.setBlurOn(value);
  };

  onRender(): void {
    const { onSelectTheme } = this.viewModel;
    const themeIndex = this.themeSelectionSource.resolve();
    const { primaryText, secondaryText } = this.themeSource.resolve();
    const { blurOn } = this.opticsSource.resolve();
    <layout flexDirection="row" alignItems="center" height={TITLE_ROW_HEIGHT} marginBottom={spacing.gap}>
      <layout flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center" marginRight={12}>
        <label value="Liquid Glass" font={systemBoldFont(22)} color={primaryText} height={26} />
        <label {...type.caption} value="macOS Tahoe · iOS 26 Design" color={secondaryText} />
      </layout>
      <GlassToggle value={blurOn} onChange={this.onChangeBlur} accessibilityLabel="玻璃模糊" />
    </layout>;
    <layout marginBottom={spacing.cardGap}>
      <GlassSegmentedControl labels={THEME_LABELS} selectedIndex={themeIndex} onChange={onSelectTheme} />
    </layout>;
  }
}
