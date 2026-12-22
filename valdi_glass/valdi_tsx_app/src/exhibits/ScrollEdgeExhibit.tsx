import { VariableBlur } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface ScrollEdgeViewModel {
  t: ThemeTokens;
}

/** Progressive blur banner, as a scroll edge effect draws it. */
export class ScrollEdgeExhibit extends Component<ScrollEdgeViewModel> {
  onRender(): void {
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
        color={this.viewModel.t.primaryText}
        width="100%"
        height={18}
      />
    </VariableBlur>;
  }
}
