import { Component } from 'valdi_core/src/Component';
import { GlassElementRef } from './GlassFocusKeys';
import { PressableComponent } from './GlassPress';
import {
  AuroraViewModel,
  IceViewModel,
  JfaGlassViewModel,
  LiquidGlassViewModel,
  LightBeamViewModel,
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
const LIGHT_BEAM_CLASS = 'ValdiLightView';
const AURORA_CLASS = 'ValdiAuroraView';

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

// Under a pointer a glass surface answers with a part of what a press does: it bends a little
// more and its highlights lift, short of the gain at which the press bloom starts. Light, not
// colour, so what is written on the glass reads as it did. A glass that lies on another glass is
// drawn as its tint and shows neither, so a control that may lie on one also names the tint it
// takes under the pointer (`hoveredGlassTint`), which the theme solved for it.
const HOVERED_REFRACT_BOOST = 3;
const HOVERED_SPECULAR_BOOST = 0.3;
const HOVERED_SPECULAR_CEILING = 1.9;

/** What a tappable glass surface takes besides the attributes of its layer. */
export interface GlassHoverLook {
  /**
   * The tint of the glass while a pointer is over it, in place of `glassTint`: one of the
   * theme's hovered tints (`controlTintHover`, `accentTintHover` and the other roles'), which
   * are told from the tint at rest and keep what is written on the glass readable. Left out,
   * the glass answers the pointer with its optics alone, which shows over the wallpaper and
   * not on another glass.
   */
  hoveredGlassTint?: string;
}

/** What a glass surface is rendered with: its own attributes, under a finger the pressed optics, under a pointer the hovered ones. */
function pressedGlassAttributes(
  attributes: LiquidGlassViewModel,
  pressed: boolean,
  hovered: boolean,
  hoveredGlassTint: string | undefined,
): LiquidGlassViewModel {
  const restGain = attributes.edrSpecularGain ?? 1.4;
  const hoveredGain = Math.max(restGain, Math.min(HOVERED_SPECULAR_CEILING, restGain + HOVERED_SPECULAR_BOOST));
  return {
    ...attributes,
    glassTint: hovered && hoveredGlassTint !== undefined ? hoveredGlassTint : attributes.glassTint,
    refractStrength: (attributes.refractStrength ?? 12) + (pressed ? PRESSED_REFRACT_BOOST : hovered ? HOVERED_REFRACT_BOOST : 0),
    edrSpecularGain: pressed ? Math.max(PRESSED_SPECULAR_FLOOR, restGain + PRESSED_SPECULAR_BOOST) : hovered ? hoveredGain : restGain,
  };
}

/**
 * A refracting liquid glass surface. Children are drawn between its backdrop and its highlights.
 * Given an `onTap`, it shows press feedback.
 */
export class LiquidGlass extends PressableComponent<LiquidGlassViewModel & GlassHoverLook & GlassElementRef> {
  onRender(): void {
    const { children, hoveredGlassTint, elementRef, ...attributes } = this.viewModel;
    if (!this.tappable) {
      <custom-view
        iosClass={LIQUID_GLASS_CLASS}
        androidClass={LIQUID_GLASS_CLASS}
        macosClass={LIQUID_GLASS_CLASS}
        ref={elementRef}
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
      ref={elementRef}
      accessibilityCategory="button"
      {...pressedGlassAttributes(attributes, this.state.pressed, this.hovered, hoveredGlassTint)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
      onHoverChange={this.onPressHover}
    >
      <slot />
    </custom-view>;
  }
}

/**
 * Liquid glass in the shape of a built-in silhouette instead of a rounded rectangle. Given an
 * `onTap`, it shows the press feedback `LiquidGlass` shows.
 */
export class JfaGlass extends PressableComponent<JfaGlassViewModel & GlassHoverLook & GlassElementRef> {
  onRender(): void {
    const { children, hoveredGlassTint, elementRef, ...attributes } = this.viewModel;
    if (!this.tappable) {
      <custom-view iosClass={JFA_GLASS_CLASS} androidClass={JFA_GLASS_CLASS} macosClass={JFA_GLASS_CLASS} ref={elementRef} {...attributes}>
        <slot />
      </custom-view>;
      return;
    }
    <custom-view
      iosClass={JFA_GLASS_CLASS}
      androidClass={JFA_GLASS_CLASS}
      macosClass={JFA_GLASS_CLASS}
      ref={elementRef}
      accessibilityCategory="button"
      {...pressedGlassAttributes(attributes, this.state.pressed, this.hovered, hoveredGlassTint)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
      onHoverChange={this.onPressHover}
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

/** A beam of light that the glasses drawn before it bend, split and carry. It takes no touches. */
export class LightBeam extends Component<LightBeamViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view
      iosClass={LIGHT_BEAM_CLASS}
      androidClass={LIGHT_BEAM_CLASS}
      macosClass={LIGHT_BEAM_CLASS}
      {...attributes}
    />;
  }
}

/** Northern lights over the whole element. It takes no touches. */
export class Aurora extends Component<AuroraViewModel> {
  onRender(): void {
    const { children, ...attributes } = this.viewModel;
    <custom-view iosClass={AURORA_CLASS} androidClass={AURORA_CLASS} macosClass={AURORA_CLASS} {...attributes} />;
  }
}

/**
 * A sheet of ice over whatever is drawn before it. It is for backgrounds: laid over one in the
 * `background` layer it becomes a part of it, which is drawn once and kept, and the glass above
 * bends and blurs the ice as it would any wallpaper.
 */
export class IceSheet extends Component<IceViewModel> {
  onRender(): void {
    const { children, frozen = 1, ...attributes } = this.viewModel;
    <LiquidGlass
      compositorLayer="background"
      {...attributes}
      glassMaterial="ice"
      glassMode="frosted"
      glassRoughness={frozen}
      glassTint="#00000000"
      refractStrength={0}
      rimIntensity={0}
      innerShadowStrength={0}
      outerStrokeAlpha={0}
      hasShadow={false}
      touchEnabled={false}
    />;
  }
}
