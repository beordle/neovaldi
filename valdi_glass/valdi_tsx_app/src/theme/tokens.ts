import { GlassMaterial } from 'glass_kit/src/GlassAttributes';
import { DARK_GLASS_THEME, GlassTheme, LIGHT_GLASS_THEME } from 'glass_kit/src/GlassTheme';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';

/**
 * What the gallery root owns: the theme, where the visitor is, which overlay is open, and the
 * few values an exhibit shares with an overlay or the dock. Everything else belongs to the
 * exhibit that shows it.
 */
export interface TahoeGlassState {
  // Theme and global optics
  activeNav: number;
  meshPreset: 'aurora' | 'midnight' | 'mist';
  toggleOn: boolean;     // header switch: full backdrop blur on the cards
  refraction: number;    // 0..1, set by the refraction slider exhibit
  glassMaterial: number; // 0=Regular Liquid, 1=Faceted Crystal, 2=Frosted Opal, 3=Clear Lens
  // Navigation and dock
  activeTab: number;
  tabMinimized: boolean;
  searchExpanded: boolean;
  listBenchMode: boolean; // false = form controls, true = the 120-row list benchmark
  // Overlays
  sheetOpen: boolean;
  menuOpen: boolean;
  alertOpen: boolean;
  bannerOpen: boolean;
  actionSheetOpen: boolean;
  previewMenuOpen: boolean;
  navDetailOpen: boolean;
  datePickerOpen: boolean;
  pullMenuOpen: boolean;
  undoToastOpen: boolean;
  undoToastMsg: string;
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

export const NAV_ITEMS: Array<{ label: string; shortLabel: string; preset: 'aurora' | 'midnight' | 'mist' }> = [
  { label: 'Tahoe Aurora', shortLabel: '极光', preset: 'aurora' },
  { label: 'Midnight Glass', shortLabel: '暗夜', preset: 'midnight' },
  { label: 'Morning Mist', shortLabel: '晨雾', preset: 'mist' },
];

/** The app-level actions pages, exhibits and overlays may ask the gallery root for. */
export interface TahoeGlassController {
  setState(partial: Partial<TahoeGlassState>): void;
  /** Applies a state change as a spring animation. `motion` is one of the `GlassMotion` tokens; defaults to `settle`. */
  animateSpring(partial: Partial<TahoeGlassState>, motion?: SpringAnimationOptions): void;
  onSelectNav(index: number): void;
  onSelectTab(index: number): void;
  onExpandTabBar(): void;
  onToggleDockMinimized(): void;
  onOpenSearch(): void;
  onSelectListMode(index: number): void;
  onChangeSwitch(value: boolean): void;
  onRefractionChange(value: number): void;
  /** Closes the action sheet and puts every optical setting back to its default. */
  onResetOptics(): void;
  onPickerChange(index: number): void;
  onStepperChange(value: number): void;
  onSelectColor(index: number): void;
  /** Replaces the status line under the button styles exhibit. */
  showActionToast(message: string): void;
  /** Shows the undo toast; `undo` runs when its button is tapped. It dismisses itself. */
  showUndoToast(message: string, undo?: () => void): void;
  onUndo(): void;
  onToggleSheet(): void;
  /** Toggles the material sheet with the overshooting spring the star's pulse uses. */
  onToggleSheetBouncy(): void;
  onToggleMenu(): void;
  onDismissMenu(): void;
  onOpenAlert(): void;
  onDismissAlert(): void;
  onConfirmAlert(): void;
  onToggleBanner(): void;
  onOpenActionSheet(): void;
  onDismissActionSheet(): void;
  onOpenPreviewMenu(): void;
  onDismissPreviewMenu(): void;
  onOpenNavDetail(): void;
  onOpenDatePicker(): void;
  onDismissDatePicker(): void;
  onOpenPullMenu(): void;
  onDismissPullMenu(): void;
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

/** The kit theme that goes with a wallpaper. */
export function glassThemeFor(meshPreset: TahoeGlassState['meshPreset']): GlassTheme {
  return meshPreset === 'mist' ? LIGHT_GLASS_THEME : DARK_GLASS_THEME;
}

export function computeThemeTokens(
  meshPreset: TahoeGlassState['meshPreset'],
  blurOn: boolean,
  refraction: number,
  glassMaterial: number,
): ThemeTokens {
  const theme = glassThemeFor(meshPreset);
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
