import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { VariableBlur } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';

const { radius, spacing, type } = GLASS_METRICS;

export interface ScrollEdgeViewModel {
}

/** Progressive blur banner, as a scroll edge effect draws it. */
export class ScrollEdgeExhibit extends Component<ScrollEdgeViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    <VariableBlur
      width="100%"
      height={46}
      borderRadius={radius.row}
      varBlurMaxLod={2.2}
      marginBottom={spacing.cardGap}
      justifyContent="center"
      alignItems="center"
    >
      <label
        {...type.labelStrong}
        value="scrollEdgeEffectStyle · 4-Tap 渐进模糊边缘"
        textAlign="center"
        color={theme.primaryText}
        width="100%"
      />
    </VariableBlur>;
  }
}
