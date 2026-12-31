import { Component } from 'valdi_core/src/Component';
import { VariableBlur } from './GlassSurface';
import { GlassEdgeFadeScrimViewModel, resolveEdgeFadeScrim, wallpaperVeil } from './GlassEdgeFade';
import { GlassThemeSource } from './GlassThemeProvider';

/**
 * The band that blurs what scrolls under a bar, by the measured law of `GLASS_EDGE_BLUR`. It goes
 * after the scroll and before the bar, and only while something is scrolled under the bar, which
 * `GlassScrolledEdges` tells: at rest there is nothing. A tab bar, a toolbar or a composer at the bottom
 * goes without: the system has nothing under those.
 *
 * It is on the overlay layer: there the engine blurs what the page has drawn, while a blur on the
 * content layer sees the background alone and would cover the page's words with it. All that is on the
 * overlay layer in a row shares one picture of what is below it, though: what of the page is on that layer
 * too, as the panes of `GlassCoverFlow` and `GlassFluidShellWall` are, is not in the blur but covered by it.
 */
export class GlassEdgeFadeScrim extends Component<GlassEdgeFadeScrimViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { edge, height, outset = 0, dark } = this.viewModel;
    const { wallpaper } = this.themeSource.resolve();
    const tintColor = this.viewModel.tintColor ?? (dark === undefined ? wallpaperVeil(wallpaper, edge) : undefined);
    const resolved = resolveEdgeFadeScrim({ ...this.viewModel, tintColor });
    <VariableBlur
      compositorLayer="overlay"
      position="absolute"
      left={-outset}
      right={-outset}
      top={resolved.top}
      bottom={resolved.bottom}
      height={height}
      varBlurGradX0={resolved.varBlurGradX0}
      varBlurGradY0={resolved.varBlurGradY0}
      varBlurGradX1={resolved.varBlurGradX1}
      varBlurGradY1={resolved.varBlurGradY1}
      varBlurMaxLod={resolved.varBlurMaxLod}
      glassTint={resolved.glassTint}
      touchEnabled={false}
      accessibilityNavigation="ignored"
    />;
  }
}
