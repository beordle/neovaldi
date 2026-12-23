import { LiquidGlassOptics } from './GlassAttributes';

export type GlassMaterialName =
  | 'card'
  | 'panel'
  | 'stage'
  | 'pane'
  | 'row'
  | 'tile'
  | 'chip'
  | 'droplet'
  | 'sheet'
  | 'modal'
  | 'menu'
  | 'chrome'
  | 'control'
  | 'selection'
  | 'thumb'
  | 'lens';

/**
 * The optics of the glass surfaces the kit draws, by role. A preset is spread onto a surface:
 * `<LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} />`. Attributes written
 * after the spread replace the preset's.
 *
 * A preset carries a tint only when the tint is part of the look in both themes; the others
 * take theirs from the `GlassTheme`, which holds the light and dark variants. An optic a preset
 * leaves out keeps the backend's default. A recessed area inside a glass is a `GlassPlatter`,
 * not a material.
 */
export const GlassMaterials: Readonly<Record<GlassMaterialName, Readonly<LiquidGlassOptics>>> = {
  /** A content card. Tinted with `theme.surfaceTint`. */
  card: { glassBlurRadius: 1.5, bevelWidth: 16, refractStrength: 16, rimIntensity: 1.1 },
  /** A card holding several controls: a shallow bevel leaves what sits near its edge undistorted. */
  panel: { bevelWidth: 11, rimIntensity: 0.82 },
  /** A card presenting a single control or readout: a deep bevel with a soft rim. */
  stage: { bevelWidth: 20, rimIntensity: 0.95 },
  /** A large card of a desktop-size layout: a wide bevel in proportion to its size. */
  pane: { glassBlurRadius: 1.5, bevelWidth: 22, refractStrength: 18, rimIntensity: 0.95 },
  /** A list row, or a card standing in a list as one: a swipe row, a disclosure group, a strip of swatches. */
  row: { bevelWidth: 18, rimIntensity: 1.0 },
  /** A tappable tile, one of a row. */
  tile: { bevelWidth: 14, refractStrength: 14 },
  /** A small pill on the wallpaper: a filter chip, a row action, a status bar. */
  chip: { glassBlurRadius: 1.2, bevelWidth: 12, refractStrength: 14 },
  /** A pill that fuses with its neighbours through a shared `mergeGroup`. */
  droplet: { glassBlurRadius: 1.2, bevelWidth: 18, refractStrength: 16 },
  /** A sheet, menu or alert above the content: more frosted, so text on it stays readable. */
  sheet: { glassBlurRadius: 2.0, bevelWidth: 20, refractStrength: 18, rimIntensity: 1.2, edrSpecularGain: 1.7 },
  /** A dialog, picker or pushed page taking over the screen: a sheet with a wider, stronger edge. */
  modal: { glassBlurRadius: 2.1, bevelWidth: 22, refractStrength: 20, rimIntensity: 1.2, edrSpecularGain: 1.7 },
  /** A menu or a button attached to a sheet: as frosted as the sheet, without its raised highlights. */
  menu: { glassBlurRadius: 2.0, bevelWidth: 18, refractStrength: 18, rimIntensity: 1.2 },
  /** Floating chrome such as a tab bar or a toolbar button. Tinted with `theme.chromeTint`. */
  chrome: { glassBlurRadius: 1.45, bevelWidth: 10, refractStrength: 10, rimIntensity: 0.85 },
  /** A button or another control sitting on a surface. Tinted with `theme.controlFill` or a role color. */
  control: { glassBlurRadius: 1.0, bevelWidth: 14, refractStrength: 12, edrSpecularGain: 1.4 },
  /**
   * A pill marking the selected item of a bar or a segmented control. Tinted with
   * `theme.selectionTint`. It says it is frosted, which its blur would make it anyway: a pill
   * that turns into a `lens` while held and back has to state the mode it comes back to, since
   * a component keeps an attribute it is no longer given.
   */
  selection: {
    glassMode: 'frosted',
    glassBlurRadius: 0.75,
    bevelWidth: 6,
    refractStrength: 9,
    rimIntensity: 0.95,
    edrSpecularGain: 1.55,
  },
  /**
   * A slider thumb at rest: barely frosted, and said to be frosted, since so small a blur would
   * otherwise make it a lens. Its tint is the theme's `thumbFill`, and it carries `KNOB_SHADOW`.
   */
  thumb: {
    glassMode: 'frosted',
    glassBlurRadius: 0.45,
    bevelWidth: 8,
    refractStrength: 10,
    rimIntensity: 1.0,
    edrSpecularGain: 1.45,
  },
  /**
   * A clear magnifying droplet, as a held thumb turns into. `glassMode` is what makes it a lens;
   * its blur only says how sharp the backdrop stays.
   */
  lens: {
    glassMode: 'lens',
    glassBlurRadius: 0.06,
    glassTint: 'rgba(255,255,255,0.12)',
    bevelWidth: 16,
    refractStrength: 28,
    rimIntensity: 1.55,
    edrSpecularGain: 2.75,
  },
};

/**
 * The shadow under a knob that rides on a track: a slider's thumb, a toggle's knob. It is what
 * separates a white knob from a light surface.
 */
export const KNOB_SHADOW = '0 1 4 rgba(0,0,0,0.24)';
