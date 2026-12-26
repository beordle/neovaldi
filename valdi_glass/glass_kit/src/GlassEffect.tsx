import { Asset } from 'valdi_core/src/Asset';
import { Component } from 'valdi_core/src/Component';
import { EffectAttributes, SurfaceViewAttributes } from './GlassAttributes';
import { followHostReducedMotion } from './GlassReducedMotion';

// What the components generated from the effect packages (GlassEffects.generated.tsx) stand on.

const EFFECT_CLASS = 'ValdiEffectView';
const IMAGE_CLASS = 'ValdiEffectImageView';

/** An image an effect reads, whatever an `<image>` can show: a URL or an asset. */
export type GlassEffectImage = string | Asset;

/** An effect package, as its generated component names it. */
export interface GlassEffectPackage {
  /** What a scene states for it: a hash of its name. */
  readonly id: number;
  /** Whether it moves by itself. */
  readonly animated: boolean;
  /** The second it stands at for a person who asked for less motion. */
  readonly reducedMotionTime: number;
  /** What it goes by besides its parameters, as the bits of `effectSenses`. */
  readonly senses: number;
}

/** The bit of `effectSenses` for how the device is held. */
const SENSES_TILT = 2;

/** What every effect takes: a box, which it fills to its corners, and what lies on it. */
export interface GlassEffectViewModel extends SurfaceViewAttributes {}

/** What an effect that moves by itself takes besides. */
export interface GlassAnimatedEffectViewModel extends GlassEffectViewModel {
  /** How fast it moves, 1 unless given. At 0 it stands still and costs no frames. */
  speed?: number;
  /** The second it starts at. */
  time?: number;
}

/** Refuses to compile unless `Names` is empty. */
export type Distinct<Names extends never> = Names;

/** The numbers and colours of an effect by where they lie; the generated component fills them in. */
type EffectSlots = { [slot in `effectParam${number}`]?: number } & { [slot in `effectColor${number}`]?: string };

type GlassEffectSurfaceViewModel = GlassAnimatedEffectViewModel & EffectSlots & {
  effect: GlassEffectPackage;
  /** In the order of the package's `inputs`. */
  images?: readonly (GlassEffectImage | undefined)[];
};

/**
 * The layer an effect is drawn in. It moves by itself while it can be seen, without rendering
 * again, and stands still for a person who asked the system for less motion.
 */
export class GlassEffectSurface extends Component<GlassEffectSurfaceViewModel> {
  private readonly reducedMotion = followHostReducedMotion();

  onCreate(): void {
    this.registerDisposable(this.reducedMotion.subscribe(() => this.scheduleRender()));
  }

  private playback(): EffectAttributes {
    const { effect, speed = 1, time = 0 } = this.viewModel;
    const reduced = this.reducedMotion.current;
    // A finger is answered whatever the person asked for: that is theirs, and no motion by itself.
    const effectSenses = reduced ? effect.senses & ~SENSES_TILT : effect.senses;
    if (!effect.animated) {
      return { effectId: effect.id, effectSenses, effectTime: 0, effectSpeed: 0 };
    }
    return { effectId: effect.id, effectSenses, effectTime: reduced ? effect.reducedMotionTime : time, effectSpeed: reduced ? 0 : speed };
  }

  onRender(): void {
    const { children, effect, images, speed, time, ...attributes } = this.viewModel;
    <custom-view iosClass={EFFECT_CLASS} androidClass={EFFECT_CLASS} macosClass={EFFECT_CLASS} {...attributes} {...this.playback()}>
      {images?.forEach((src, slot) => {
        if (src === undefined) {
          return;
        }
        <custom-view
          key={`image${slot}`}
          iosClass={IMAGE_CLASS}
          androidClass={IMAGE_CLASS}
          macosClass={IMAGE_CLASS}
          effectImageSlot={slot}
          src={src}
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
        />;
      })}
      <slot />
    </custom-view>;
  }
}
