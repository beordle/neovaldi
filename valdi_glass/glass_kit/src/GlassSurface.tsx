import { Component } from 'valdi_core/src/Component';
import { PressableComponent } from './GlassPress';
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

// A pressed glass surface bends and catches more light, as if pushed toward the viewer. The
// shader starts its press bloom once the specular gain passes 1.95, so a pressed surface is
// always raised above that, whatever gain it rests at.
const PRESSED_REFRACT_BOOST = 9;
const PRESSED_SPECULAR_BOOST = 0.7;
const PRESSED_SPECULAR_FLOOR = 2.4;

/** What a glass surface is rendered with: its own attributes, and under a finger the pressed optics. */
function pressedGlassAttributes(attributes: LiquidGlassViewModel, pressed: boolean): LiquidGlassViewModel {
  const restGain = attributes.edrSpecularGain ?? 1.4;
  return {
    ...attributes,
    refractStrength: (attributes.refractStrength ?? 12) + (pressed ? PRESSED_REFRACT_BOOST : 0),
    edrSpecularGain: pressed ? Math.max(PRESSED_SPECULAR_FLOOR, restGain + PRESSED_SPECULAR_BOOST) : restGain,
  };
}

/**
 * A refracting liquid glass surface. Children are drawn between its backdrop and its highlights.
 * Given an `onTap`, it shows press feedback.
 */
export class LiquidGlass extends PressableComponent<LiquidGlassViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    if (!this.tappable) {
      <custom-view
        iosClass={LIQUID_GLASS_CLASS}
        androidClass={LIQUID_GLASS_CLASS}
        macosClass={LIQUID_GLASS_CLASS}
        {...attributes}
      >
        <slot />
      </custom-view>;
      return;
    }
    <custom-view
      iosClass={LIQUID_GLASS_CLASS}
      androidClass={LIQUID_GLASS_CLASS}
      macosClass={LIQUID_GLASS_CLASS}
      accessibilityCategory="button"
      {...pressedGlassAttributes(attributes, this.state.pressed)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
    >
      <slot />
    </custom-view>;
  }
}

/**
 * Liquid glass in the shape of a built-in silhouette instead of a rounded rectangle. Given an
 * `onTap`, it shows the press feedback `LiquidGlass` shows.
 */
export class JfaGlass extends PressableComponent<JfaGlassViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    if (!this.tappable) {
      <custom-view iosClass={JFA_GLASS_CLASS} androidClass={JFA_GLASS_CLASS} macosClass={JFA_GLASS_CLASS} {...attributes}>
        <slot />
      </custom-view>;
      return;
    }
    <custom-view
      iosClass={JFA_GLASS_CLASS}
      androidClass={JFA_GLASS_CLASS}
      macosClass={JFA_GLASS_CLASS}
      accessibilityCategory="button"
      {...pressedGlassAttributes(attributes, this.state.pressed)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
    >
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
