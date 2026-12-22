import { LiquidGlassOptics } from './GlassAttributes';

export type GlassMaterialName = 'card' | 'sheet' | 'chrome' | 'control' | 'selection' | 'thumb' | 'lens';

/**
 * The optics of the glass surfaces the kit draws, by role. A preset is spread onto a surface:
 * `<LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} />`. Attributes written
 * after the spread replace the preset's.
 *
 * A preset carries a tint only when the tint is part of the look in both themes; the others
 * take theirs from the `GlassTheme`, which holds the light and dark variants. A recessed area
 * inside a glass is a `GlassPlatter`, not a material.
 */
export const GlassMaterials: Readonly<Record<GlassMaterialName, Readonly<LiquidGlassOptics>>> = {
  /** A content card. Tinted with `theme.surfaceTint`. */
  card: { glassBlurRadius: 1.5, bevelWidth: 16, refractStrength: 16, rimIntensity: 1.1 },
  /** A sheet, menu or alert above the content: more frosted, so text on it stays readable. */
  sheet: { glassBlurRadius: 2.0, bevelWidth: 20, refractStrength: 18, rimIntensity: 1.2, edrSpecularGain: 1.7 },
  /** Floating chrome such as a tab bar or a toolbar button. Tinted with `theme.chromeTint`. */
  chrome: { glassBlurRadius: 1.45, bevelWidth: 10, refractStrength: 10, rimIntensity: 0.85 },
  /** A button or another control sitting on a surface. Tinted with `theme.controlFill` or a role color. */
  control: { glassBlurRadius: 1.0, bevelWidth: 14, refractStrength: 12, edrSpecularGain: 1.4 },
  /** A pill marking the selected item of a bar or a segmented control. Tinted with `theme.selectionTint`. */
  selection: { glassBlurRadius: 0.75, bevelWidth: 6, refractStrength: 9, rimIntensity: 0.95, edrSpecularGain: 1.55 },
  /** A slider thumb at rest: nearly opaque white, frosted just enough not to magnify. */
  thumb: {
    glassBlurRadius: 0.45,
    glassTint: 'rgba(255,255,255,0.82)',
    bevelWidth: 8,
    refractStrength: 10,
    rimIntensity: 1.0,
    edrSpecularGain: 1.45,
  },
  /**
   * A clear magnifying droplet, as a held thumb turns into. The backend draws a glass as a lens
   * rather than as frosted glass when its blur is below 0.45; this preset is how to ask for one.
   */
  lens: {
    glassBlurRadius: 0.06,
    glassTint: 'rgba(255,255,255,0.12)',
    bevelWidth: 16,
    refractStrength: 28,
    rimIntensity: 1.55,
    edrSpecularGain: 2.75,
  },
};
