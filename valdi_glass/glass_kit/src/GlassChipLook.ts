import { GlassTheme } from './GlassTheme';

/** What a chip is drawn with, by whether it is chosen and whether it can be used. */
export interface GlassChipLook {
  glassTint: string;
  /** The tint under a pointer, for a chip whose tint is a colour; undefined leaves the pointer to the glass's optics. */
  hoveredGlassTint: string | undefined;
  /** Colour of the label and of the check. */
  content: string;
  /** How opaque the label and the check are drawn; undefined is fully. */
  contentOpacity: number | undefined;
  /** Whether the label is bold and the check shows. */
  marked: boolean;
  /** A chosen chip bends and catches more light than one that is not. */
  refractStrength: number;
  rimIntensity: number;
}

const CHOSEN_OPTICS = { refractStrength: 16, rimIntensity: 1.25 };
const RESTING_OPTICS = { refractStrength: 10, rimIntensity: 0.85 };

/**
 * The look of a chip. A chosen one carries the accent as glass does, in `accentTint` with
 * `onAccentTint` content, rather than as a flat fill. One that cannot be used keeps its mark and
 * loses the accent, as every disabled glass control loses its role's tint.
 */
export function glassChipLook(theme: GlassTheme, selected: boolean, enabled: boolean): GlassChipLook {
  const accented = selected && enabled;
  return {
    glassTint: accented ? theme.accentTint : theme.surfaceTint,
    hoveredGlassTint: accented ? theme.accentTintHover : enabled ? theme.surfaceTintHover : undefined,
    content: accented ? theme.onAccentTint : theme.primaryText,
    contentOpacity: enabled ? undefined : theme.disabledOpacity,
    marked: selected,
    ...(accented ? CHOSEN_OPTICS : RESTING_OPTICS),
  };
}
