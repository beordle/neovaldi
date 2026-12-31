import { resolveEdgeFadeScrim, wallpaperEdgeColor } from 'glass_kit/src/GlassEdgeFade';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { VariableBlur } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';

const { radius, spacing, type } = GLASS_METRICS;

const HEIGHT = 46;

export interface ScrollEdgeViewModel {
}

/** The blur that `GlassEdgeFadeScrim` draws under a bar, as a banner of its own. */
export class ScrollEdgeExhibit extends Component<ScrollEdgeViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { varBlurGradX0, varBlurGradY0, varBlurGradX1, varBlurGradY1, varBlurMaxLod, glassTint } = resolveEdgeFadeScrim({
      edge: 'top',
      height: HEIGHT,
      tintColor: wallpaperEdgeColor(theme.wallpaper, 'top'),
    });
    <VariableBlur
      width="100%"
      height={HEIGHT}
      borderRadius={radius.row}
      varBlurGradX0={varBlurGradX0}
      varBlurGradY0={varBlurGradY0}
      varBlurGradX1={varBlurGradX1}
      varBlurGradY1={varBlurGradY1}
      varBlurMaxLod={varBlurMaxLod}
      glassTint={glassTint}
      marginBottom={spacing.cardGap}
      justifyContent="center"
      alignItems="center"
    >
      <label
        {...type.labelStrong}
        value="scrollEdgeEffectStyle · 渐进模糊边缘"
        textAlign="center"
        color={theme.primaryText}
        width="100%"
      />
    </VariableBlur>;
  }
}
