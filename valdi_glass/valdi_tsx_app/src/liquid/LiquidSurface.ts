import { LiquidGlassOptics } from 'glass_kit/src/GlassAttributes';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { ChatPalette } from '../chat/ChatPalette';

/** What the drops are made of. They have the same shapes and fuse alike in every kind. */
export type SurfaceKind = 'glass' | 'ground' | 'mixed' | 'solid';

/** What a drop is for: text is read on it, or it is only pressed and dragged. */
export type DropRole = 'read' | 'handled';

export type LiquidSurfaces = Readonly<Record<DropRole, LiquidGlassOptics>>;

/**
 * Every surface gives a value to the same attributes, since a drop that changes surface keeps an
 * attribute it is no longer given.
 */
export function liquidSurfaces(kind: SurfaceKind, palette: ChatPalette): LiquidSurfaces {
  const glass: LiquidGlassOptics = {
    ...GlassMaterials.chrome,
    glassTint: palette.theme.chromeTint,
    glassRoughness: 0,
    glassBodyInset: 0,
    innerBevelWidth: 2.8,
    edrSpecularGain: 1.35,
    outerStrokeAlpha: 0,
  };
  // Ground on its face, where nothing behind can be read but its colors; its edge is clear.
  const ground: LiquidGlassOptics = {
    ...glass,
    glassBlurRadius: 3,
    glassTint: palette.ground,
    glassRoughness: 0.6,
    glassBodyInset: 9,
  };
  // Opaque, with no edge that bends or shines.
  const solid: LiquidGlassOptics = {
    ...glass,
    glassTint: palette.solid,
    refractStrength: 0,
    rimIntensity: 0,
    innerBevelWidth: 1,
    edrSpecularGain: 1,
    outerStrokeAlpha: 0.3,
  };
  switch (kind) {
    case 'glass':
      return { read: glass, handled: glass };
    case 'ground':
      return { read: ground, handled: ground };
    case 'mixed':
      return { read: ground, handled: glass };
    case 'solid':
      return { read: solid, handled: solid };
  }
}
