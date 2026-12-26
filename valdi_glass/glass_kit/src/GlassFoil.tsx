import { Component } from 'valdi_core/src/Component';
import { SurfaceViewAttributes } from './GlassAttributes';
import { Foil as FoilEffect } from './GlassEffects.generated';
import { FOIL_PATTERNS, FoilPattern } from './GlassFoilPattern';

/**
 * A holographic foil. Its colours are not in it: they are the light of a lamp over the screen, split
 * by the grooves pressed into it, so they move as the element, or one it is in, is tilted.
 */
export interface FoilViewModel extends SurfaceViewAttributes {
  /** What is pressed into it: `rainbow` unless given. */
  foilPattern?: FoilPattern;
  /** How much of its light it gives, 0 to 1. */
  foilStrength?: number;
  /** The size of its clouds, splinters, flakes, pyramids or hairs, in points of the screen: what scales the foil does not scale them. */
  foilGrain?: number;
  /** Two foils of one pattern that differ in this do not look alike. */
  foilSeed?: number;
  /** What its light is multiplied by. */
  foilTint?: string;
}

/** A holographic foil over whatever is drawn before it. It takes no touches. */
export class Foil extends Component<FoilViewModel> {
  onRender(): void {
    const { children, foilPattern = 'rainbow', foilStrength, foilGrain, foilSeed, foilTint, ...surface } = this.viewModel;
    <FoilEffect {...surface} pattern={FOIL_PATTERNS[foilPattern]} strength={foilStrength} grain={foilGrain} seed={foilSeed} tint={foilTint} />;
  }
}
