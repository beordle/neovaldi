import { LiquidGlassOptics } from 'glass_kit/src/GlassAttributes';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { ChatPalette } from '../chat/ChatPalette';

/** What the drops are made of. They have the same shapes and fuse alike in either. */
export type SurfaceKind = 'glass' | 'solid';

/**
 * Both kinds give a value to the same attributes, since a drop that changes kind keeps an
 * attribute it is no longer given.
 */
export function liquidSurface(kind: SurfaceKind, palette: ChatPalette): LiquidGlassOptics {
  const glass = {
    ...GlassMaterials.chrome,
    glassTint: palette.theme.chromeTint,
    innerBevelWidth: 2.8,
    edrSpecularGain: 1.35,
    outerStrokeAlpha: 0,
  };
  return kind === 'glass'
    ? glass
    : {
        ...glass,
        // Opaque, so nothing behind shows, and with no edge that bends or shines.
        glassTint: palette.solid,
        refractStrength: 0,
        rimIntensity: 0,
        innerBevelWidth: 1,
        edrSpecularGain: 1,
        outerStrokeAlpha: 0.3,
      };
}
