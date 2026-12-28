import { Component } from 'valdi_core/src/Component';
import { VariableBlur } from './GlassSurface';

export type GlassEdgeFadeEdge = 'top' | 'bottom';

export interface GlassEdgeFadeScrimViewModel {
  /** Which edge of the scroll viewport to soften. */
  readonly edge: GlassEdgeFadeEdge;
  /** Height of the progressive blur band in points. */
  readonly height: number;
  /** Distance from the chosen edge in points (e.g. safe area inset). Defaults to `0`. */
  readonly offset?: number;
  /** Surface color RGB string (e.g. `"245, 247, 253"`) or full CSS `rgba(...)` tint override. */
  readonly tintColor?: string;
  /** Whether the surrounding surface is dark; selects default soft surface veil when `tintColor` is omitted. */
  readonly dark?: boolean;
  /** Peak mip LOD at the opaque edge of the ramp. Defaults to `2.6`. */
  readonly maxLod?: number;
}

export interface ResolvedEdgeFadeScrim {
  readonly top?: number;
  readonly bottom?: number;
  readonly varBlurGradX0: number;
  readonly varBlurGradY0: number;
  readonly varBlurGradX1: number;
  readonly varBlurGradY1: number;
  readonly varBlurMaxLod: number;
  readonly glassTint: string;
}

/**
 * Resolves Apple iOS 26 `.scrollEdgeEffectStyle(.soft)` progressive blur ramp
 * and soft surface veil parameters for `ValdiVariableBlurView`.
 */
export function resolveEdgeFadeScrim(vm: GlassEdgeFadeScrimViewModel): ResolvedEdgeFadeScrim {
  const isTop = vm.edge === 'top';
  const offset = vm.offset ?? 0;
  const dark = Boolean(vm.dark);
  const tintAlpha = dark ? (isTop ? 0.36 : 0.28) : isTop ? 0.32 : 0.22;
  const defaultRgb = dark ? '14, 17, 23' : '245, 247, 253';
  const glassTint =
    vm.tintColor && (vm.tintColor.startsWith('rgba(') || vm.tintColor.startsWith('rgb(') || vm.tintColor.startsWith('#'))
      ? vm.tintColor
      : `rgba(${vm.tintColor ?? defaultRgb}, ${tintAlpha})`;

  return {
    top: isTop ? offset : undefined,
    bottom: isTop ? undefined : offset,
    varBlurGradX0: 0,
    varBlurGradY0: isTop ? 0.04 : 0.92,
    varBlurGradX1: 0,
    varBlurGradY1: isTop ? 1.0 : 0.0,
    varBlurMaxLod: vm.maxLod ?? 2.6,
    glassTint,
  };
}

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
