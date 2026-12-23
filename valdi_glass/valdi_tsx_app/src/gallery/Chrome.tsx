import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { CUSTOM_THEME_LABEL, GALLERY_THEMES } from '../theme/themes';

export interface GalleryWallpaperViewModel {
  /** The theme's wallpaper: the nine control colours of the mesh gradient. */
  colors: readonly number[];
}

/**
 * The wallpaper, on the compositor's background layer. That layer is cached and redrawn only
 * when the theme changes.
 */
export class GalleryWallpaper extends Component<GalleryWallpaperViewModel> {
  onRender(): void {
    <MeshGradient
      compositorLayer="background"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      meshColors={this.viewModel.colors}
    />;
  }
}

const THEME_LABELS = [...GALLERY_THEMES.map(item => item.shortLabel), CUSTOM_THEME_LABEL];

export interface GalleryHeaderViewModel {
  primaryText: string;
  subText: string;
  /** Position of the blur switch. */
  blurOn: boolean;
  themeIndex: number;
  onChangeBlur: (value: boolean) => void;
  onSelectTheme: (index: number) => void;
}

/** Page header: title, the blur switch, and the wallpaper theme selector. */
export class GalleryHeader extends Component<GalleryHeaderViewModel> {
  onRender(): void {
    const { primaryText, subText, blurOn, themeIndex, onChangeBlur, onSelectTheme } = this.viewModel;
    <layout flexDirection="row" alignItems="center" height={40} marginBottom={8}>
      <layout flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center" marginRight={12}>
        <label value="Liquid Glass" font={systemBoldFont(22)} color={primaryText} height={26} />
        <label value="macOS Tahoe · iOS 26 Design" font={systemFont(11)} color={subText} height={14} />
      </layout>
      <GlassToggle value={blurOn} onChange={onChangeBlur} accessibilityLabel="玻璃模糊" />
    </layout>;
    <layout marginBottom={10}>
      <GlassSegmentedControl labels={THEME_LABELS} selectedIndex={themeIndex} onChange={onSelectTheme} />
    </layout>;
  }
}
