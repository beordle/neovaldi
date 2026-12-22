import { Component } from 'valdi_core/src/Component';
import {
  JfaGlassViewModel,
  LiquidGlassViewModel,
  MeshGradientViewModel,
  OpticalViewModel,
  VariableBlurViewModel,
} from './GlassAttributes';

// Layer class names registered by the glass rendering backend. The backend draws every platform
// itself, so the same name is used for all of them.
const OPTICAL_CLASS = 'ValdiGlassView';
const LIQUID_GLASS_CLASS = 'LiquidGlassView';
const JFA_GLASS_CLASS = 'JfaGlassView';
const VARIABLE_BLUR_CLASS = 'ValdiVariableBlurView';
const MESH_GRADIENT_CLASS = 'ValdiMeshGradientView';

/** A plain container that can carry gradients, shadows and compositor layer routing. */
export class OpticalView extends Component<OpticalViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view iosClass={OPTICAL_CLASS} androidClass={OPTICAL_CLASS} macosClass={OPTICAL_CLASS} {...attributes}>
      <slot />
    </custom-view>;
  }
}

/** A refracting liquid glass surface. Children are drawn between its backdrop and its highlights. */
export class LiquidGlass extends Component<LiquidGlassViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view
      iosClass={LIQUID_GLASS_CLASS}
      androidClass={LIQUID_GLASS_CLASS}
      macosClass={LIQUID_GLASS_CLASS}
      {...attributes}
    >
      <slot />
    </custom-view>;
  }
}

/** Liquid glass in the shape of a built-in silhouette instead of a rounded rectangle. */
export class JfaGlass extends Component<JfaGlassViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view iosClass={JFA_GLASS_CLASS} androidClass={JFA_GLASS_CLASS} macosClass={JFA_GLASS_CLASS} {...attributes}>
      <slot />
    </custom-view>;
  }
}

/** A band whose backdrop blur ramps up along a gradient, as under a scrolling toolbar. */
export class VariableBlur extends Component<VariableBlurViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view
      iosClass={VARIABLE_BLUR_CLASS}
      androidClass={VARIABLE_BLUR_CLASS}
      macosClass={VARIABLE_BLUR_CLASS}
      {...attributes}
    >
      <slot />
    </custom-view>;
  }
}

/** An animated mesh gradient, normally used as the wallpaper behind glass. */
export class MeshGradient extends Component<MeshGradientViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view
      iosClass={MESH_GRADIENT_CLASS}
      androidClass={MESH_GRADIENT_CLASS}
      macosClass={MESH_GRADIENT_CLASS}
      {...attributes}
    >
      <slot />
    </custom-view>;
  }
}
