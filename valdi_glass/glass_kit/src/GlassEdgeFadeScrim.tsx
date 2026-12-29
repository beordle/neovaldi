import { Component } from 'valdi_core/src/Component';
import { VariableBlur } from './GlassSurface';
import { GlassEdgeFadeScrimViewModel, resolveEdgeFadeScrim } from './GlassEdgeFade';

/**
 * Progressive-blur scroll-edge fade band backed by `ValdiVariableBlurView`.
 * Pairs with the monotonic mip pyramid + 9-tap concentric disk kernel in
 * `valdi_glass.wgsl` (`var_blur_fs`) across iOS, macOS, Android, and Web.
 */
export class GlassEdgeFadeScrim extends Component<GlassEdgeFadeScrimViewModel> {
  onRender(): void {
    const resolved = resolveEdgeFadeScrim(this.viewModel);
    <VariableBlur
      position="absolute"
      left={0}
      right={0}
      top={resolved.top}
      bottom={resolved.bottom}
      height={this.viewModel.height}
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
