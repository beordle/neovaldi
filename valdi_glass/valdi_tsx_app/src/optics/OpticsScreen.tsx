import { GlassThemeController } from 'glass_kit/src/GlassAppearance';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { OpticalPrimitivesExhibit } from '../exhibits/OpticalPrimitivesExhibit';
import { TahoeGlassViewModel } from '../TahoeGlassApp';
import { GalleryOpticsProvider, GalleryOpticsStore } from '../theme/GalleryOptics';
import { GALLERY_THEMES } from '../theme/themes';

const OPTICS_MESH_COLORS = [
  0x1e1b4b, 0x3b82f6, 0xec4899,
  0x0f766e, 0x7c3aed, 0xf59e0b,
  0x0f172a, 0x06b6d4, 0x6366f1,
] as const;

/**
 * Dedicated full-screen showcase for NeoValdi's extended optical primitives (`?screen=optics`).
 *
 * @Component
 */
export class OpticsScreen extends Component<TahoeGlassViewModel> {
  private readonly memory = new ExhibitMemory();
  private readonly themes = new GlassThemeController(GALLERY_THEMES[0].pair);
  private readonly opticsStore = new GalleryOpticsStore();

  onRender(): void {
    const safeTop = this.viewModel?.safeAreaTop ?? 0;
    const safeBottom = this.viewModel?.safeAreaBottom ?? 0;
    <GlassThemeProvider value={this.themes.store}>
      <GalleryOpticsProvider value={this.opticsStore}>
        <view width="100%" height="100%">
          <MeshGradient
            position="absolute"
            top={0}
            left={0}
            right={0}
            bottom={0}
            compositorLayer="background"
            meshColors={OPTICS_MESH_COLORS}
            meshTime={1.2}
          />
          <scroll
            width="100%"
            height="100%"
            paddingTop={safeTop + 56}
            paddingBottom={safeBottom + 36}
            paddingLeft={18}
            paddingRight={18}
          >
            <view width="100%" maxWidth={780} alignSelf="center">
              <OpticalPrimitivesExhibit memory={this.memory} />
            </view>
          </scroll>
        </view>
      </GalleryOpticsProvider>
    </GlassThemeProvider>;
  }
}
