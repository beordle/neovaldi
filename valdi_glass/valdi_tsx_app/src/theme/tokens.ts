import { GlassMaterial } from 'glass_kit/src/GlassAttributes';
import { GlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';

/**
 * What the gallery root owns: the theme, where the visitor is, which overlay is presented, and the
 * few values an exhibit shares with an overlay or the dock. Everything else belongs to the
 * exhibit that shows it.
 */
export interface TahoeGlassState {
  // Theme and global optics
  themeIndex: number;    // into GALLERY_THEMES; CUSTOM_THEME_INDEX shows the theme customRecipe generates
  /** The recipe of the custom theme. The theme lab shows and edits it. */
  customRecipe: GlassThemeRecipe;
  toggleOn: boolean;     // header switch: full backdrop blur on the cards
  refraction: number;    // 0..1, shown and set by the control card's slider
  glassMaterial: number; // 0=Regular Liquid, 1=Faceted Crystal, 2=Frosted Opal, 3=Clear Lens
  // Navigation and dock
  activeTab: number;
  tabMinimized: boolean;
  searchExpanded: boolean;
  listBenchMode: boolean; // false = form controls, true = the 120-row list benchmark
  // Overlays
  /** The overlay taking the screen, if any. Presenting another replaces it. */
  presentedOverlay?: OverlayId;
  // The banner and the undo toast float beside whatever is presented, so each has its own flag.
  bannerOpen: boolean;
  undoToastOpen: boolean;
  undoToastMsg: string;
  undoToastCanUndo: boolean; // false when the toast only reports something
  // Values an exhibit shares with an overlay or the dock
  actionToast: string;
  pickerIdx: number;     // 0..4, shown by the preview menu and the navigation detail
  stepperVal: number;    // 0..10, shown by the navigation detail
  colorIdx: number;      // 0..5 accent swatch, used by the list exhibits and the date picker
  selectedDay: number;   // 1..31 (Dec 2026)
  menuChoice: string;
  badgeCount: number;
  /** Counts "reset all optics" requests; an exhibit that sees it change returns to its defaults. */
  opticsResetCount: number;
}

/** The optical settings a visitor starts with and "reset all optics" returns to. */
export const DEFAULT_BLUR_ON = true;
export const DEFAULT_REFRACTION = 0.72;

/** The overlays that take the screen one at a time. */
export type OverlayId =
  | 'sheet'
  | 'menu'
  | 'alert'
  | 'actionSheet'
  | 'previewMenu'
  | 'navDetail'
  | 'datePicker'
  | 'pullMenu';

export const SWATCH_COLORS: Array<{ name: string; hex: string; tint: string }> = [
  { name: '海湾蓝', hex: '#0A84FF', tint: 'rgba(10,132,255,0.46)' },
  { name: '星云紫', hex: '#AF52DE', tint: 'rgba(175,82,222,0.46)' },
  { name: '绯红粉', hex: '#FF2D55', tint: 'rgba(255,45,85,0.46)' },
  { name: '落日橙', hex: '#FF9500', tint: 'rgba(255,149,0,0.46)' },
  { name: '翡翠绿', hex: '#30D158', tint: 'rgba(48,209,88,0.46)' },
  { name: '冰川青', hex: '#5AC8FA', tint: 'rgba(90,200,250,0.46)' },
];

export const PICKER_MODES: string[] = [
  '60Hz · 节能标准',
  '90Hz · 顺滑响应',
  '120Hz · ProMotion',
  '144Hz · 电竞高刷',
  '240Hz · 极限低延迟',
];

/** The materials the visitor picks from, in the order `TahoeGlassState.glassMaterial` counts them, each with the blur its cards take. */
export const GLASS_MATERIALS: Array<{ label: string; material: GlassMaterial; blur: number }> = [
  { label: 'Regular', material: 'liquid',  blur: 1.5 },
  { label: 'Crystal', material: 'crystal', blur: 1.2 },
  { label: 'Opal',    material: 'opal',    blur: 2.1 },
  // Below `LENS_BLUR_LIMIT`: a card of this material is a clear lens.
  { label: 'Clear',   material: 'acrylic', blur: 0.35 },
];

/**
 * `materialFlags` of liquid glass with the faintest frost grain (level 1 of 15, in the bits
 * above the material profile), which no named material has.
 */
export const FAINT_GRAIN_MATERIAL_FLAGS = 1 << 4;

/** The app-level actions pages, exhibits and overlays may ask the gallery root for. */
export interface TahoeGlassController {
  setState(partial: Partial<TahoeGlassState>): void;
  /** Applies a state change as a spring animation. `motion` is one of the `GlassMotion` tokens; defaults to `settle`. */
  animateSpring(partial: Partial<TahoeGlassState>, motion?: SpringAnimationOptions): void;
  /** Switches to the theme at `index` of `GALLERY_THEMES`; the wallpaper and glass tints blend over. */
  onSelectTheme(index: number): void;
  /** Replaces the custom theme's recipe and shows the theme it generates. */
  onChangeCustomRecipe(recipe: GlassThemeRecipe): void;
  onSelectTab(index: number): void;
  onExpandTabBar(): void;
  onToggleDockMinimized(): void;
  onOpenSearch(): void;
  onSelectListMode(index: number): void;
  onChangeSwitch(value: boolean): void;
  onRefractionChange(value: number): void;
  /** Dismisses the presented overlay and puts every optical setting back to its default. */
  onResetOptics(): void;
  onPickerChange(index: number): void;
  onStepperChange(value: number): void;
  onSelectColor(index: number): void;
  /** Replaces the status line under the button styles exhibit. */
  showActionToast(message: string): void;
  /** Shows the undo toast, with its undo button if `undo` is given, which then runs when it is tapped. It dismisses itself. */
  showUndoToast(message: string, undo?: () => void): void;
  onUndo(): void;
  /**
   * Presents `overlay` in place of whichever one is showing. It arrives on its own spring
   * unless `motion`, one of the `GlassMotion` tokens, is given.
   */
  present(overlay: OverlayId, motion?: SpringAnimationOptions): void;
  /** Presents `overlay`, or dismisses it if it is the one showing; either way on the spring `present` would use. */
  toggle(overlay: OverlayId, motion?: SpringAnimationOptions): void;
  /** Dismisses the presented overlay. `motion` defaults to `GlassMotion.dismiss`. */
  dismiss(motion?: SpringAnimationOptions): void;
  /** Drops the banner in, dismissing the presented overlay as it does. */
  showBanner(): void;
  onToggleBanner(): void;
}

/** Colours and optics every glass card on the page shares. */
export interface ThemeTokens {
  theme: GlassTheme;
  isLight: boolean;
  primaryText: string;
  subText: string;
  cardTint: string;
  /** Whether the header switch leaves the cards their full backdrop blur. */
  blurOn: boolean;
  liveRefract: number;
  /** The material the visitor picked for the glass on the page. */
  activeMaterial: GlassMaterial;
  cardBlur: number;
}

export function computeThemeTokens(
  theme: GlassTheme,
  blurOn: boolean,
  refraction: number,
  glassMaterial: number,
): ThemeTokens {
  const isLight = theme.isLight;
  const matPreset = GLASS_MATERIALS[glassMaterial] ?? GLASS_MATERIALS[0];
  return {
    theme,
    isLight,
    primaryText: theme.primaryText,
    subText: theme.secondaryText,
    cardTint: theme.surfaceTint,
    blurOn,
    liveRefract: refractStrengthFor(refraction),
    activeMaterial: matPreset.material,
    cardBlur: blurOn ? matPreset.blur : Math.min(0.7, matPreset.blur),
  };
}

/** Refraction strength of a card for a slider position from 0 to 1. */
export function refractStrengthFor(refraction: number): number {
  return 6 + refraction * 10;
}

/** Where page chrome sits so that it clears the screen edges covered by system UI. */
export interface LayoutInsets {
  /** Top of the page content, of the banner, and bottom of the dock, clear of system UI. */
  contentTop: number;
  bannerTop: number;
  dockBottom: number;
  /** Height of the covered strip at the bottom: surfaces anchored there extend through it, their content stops above it. */
  bottomInset: number;
}

/**
 * `safeAreaTop` and `safeAreaBottom` are the screen edges covered by system UI. A host that
 * does not report them leaves them undefined and gets a fixed allowance for a status bar;
 * a host that reports zero gets the plain margin.
 */
export function computeLayoutInsets(safeAreaTop?: number, safeAreaBottom?: number): LayoutInsets {
  const bottomInset = safeAreaBottom ?? 0;
  return {
    contentTop: safeAreaTop === undefined ? 42 : Math.max(16, safeAreaTop + 10),
    bannerTop: safeAreaTop === undefined ? 38 : Math.max(12, safeAreaTop + 4),
    dockBottom: Math.max(18, bottomInset),
    bottomInset,
  };
}
