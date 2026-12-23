import { VariableBlur } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';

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
      borderRadius={16}
      varBlurMaxLod={2.2}
      marginBottom={12}
      justifyContent="center"
      alignItems="center"
    >
      <label
        value="scrollEdgeEffectStyle · 4-Tap 渐进模糊边缘"
        font={systemBoldFont(12)}
        textAlign="center"
        color={theme.primaryText}
        width="100%"
        height={18}
      />
    </VariableBlur>;
  }
}
