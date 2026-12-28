import { clamp } from './GlassGeometry';
import { GlassMaterial, GlassMode } from './GlassAttributes';

/** Rectangle in points within a fluid-shell wall's coordinate space. */
export interface GlassFluidShellRect {
  readonly left: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;
}

/** Optical parameters for the single continuous refractive glass shell. */
export interface GlassFluidShellOptics {
  readonly glassMode: GlassMode;
  readonly glassMaterial: GlassMaterial;
  readonly glassBlurRadius: number;
  readonly glassTint: string;
  readonly bevelWidth: number;
  readonly refractStrength: number;
  readonly rimIntensity: number;
}

/** Curated editorial palette for a fluid-shell site/card surface. */
export interface GlassFluidShellPalette {
  readonly name: string;
  readonly background: string;
  readonly backgroundEnd: string;
  readonly ink: string;
  readonly muted: string;
  readonly accent: string;
  readonly pillBackground: string;
  readonly pillInk: string;
  readonly light: string;
  readonly tint: string;
}

/**
 * Design tokens for the Fluid Shell wall (`流体壳`):
 * one continuous glass shell shared across an entire wall of cards,
 * flowing to whichever item is focused and drawing its trailing glass tail after it.
 */
export interface GlassFluidShellTokens {
  /** Number of columns at compact phone widths (default 3). */
  readonly columns: number;
  /** Number of columns at wide / tablet / desktop widths (default 4). */
  readonly wideColumns: number;
  /** Viewport width threshold (pt) to switch from `columns` to `wideColumns`. */
  readonly wideBreakpoint: number;
  /** Card height / width aspect ratio (2:3 editorial poster = 1.5). */
  readonly aspectRatio: number;
  /** Uniform horizontal and vertical gap between cards in points. */
  readonly gap: number;
  /** Horizontal outer margin of the wall in points. */
  readonly margin: number;
  /** Corner radius of each card in points. */
  readonly cardRadius: number;
  /** How far the continuous glass shell extends past the active card on each side (pt). */
  readonly rimWidth: number;
  /** Scale multiplier of the currently focused card. */
  readonly activeScale: number;
  /** Inset of the trailing glass piece inside the shell at rest (pt), so it adds nothing to the resting outline. */
  readonly tailInset: number;
  /** Delay (ms) before the trailing glass piece sets off toward the newly focused card. */
  readonly tailDelayMs: number;
  /** Maximum finger travel (pt) still treated as a tap rather than a scrub drag. */
  readonly tapSlop: number;
  /** Dimming veil over unfocused cards so the focused card pops forward cleanly. */
  readonly inactiveScrim: string;
  /** Refractive crystal glass optics for the shell and trailing piece. */
  readonly shellOptics: GlassFluidShellOptics;
}

/** Computed geometry of a fluid-shell wall grid. */
export interface GlassFluidShellGridLayout {
  readonly viewportWidth: number;
  readonly columns: number;
  readonly rows: number;
  readonly cellWidth: number;
  readonly cellHeight: number;
  readonly gap: number;
  readonly margin: number;
  readonly topPadding: number;
  readonly bottomPadding: number;
  readonly totalHeight: number;
}

export const GLASS_FLUID_SHELL_TOKENS_DARK: GlassFluidShellTokens = {
  columns: 3,
  wideColumns: 4,
  wideBreakpoint: 600,
  aspectRatio: 1.5,
  gap: 18,
  margin: 18,
  cardRadius: 14,
  rimWidth: 10,
  activeScale: 1.07,
  tailInset: 22,
  tailDelayMs: 90,
  tapSlop: 10,
  inactiveScrim: 'rgba(6, 6, 12, 0.40)',
  shellOptics: {
    glassMode: 'frosted',
    glassMaterial: 'crystal',
    glassBlurRadius: 0,
    glassTint: 'rgba(255, 255, 255, 0.10)',
    bevelWidth: 10,
    refractStrength: 9,
    rimIntensity: 1.5,
  },
};

export const GLASS_FLUID_SHELL_TOKENS_LIGHT: GlassFluidShellTokens = {
  columns: 3,
  wideColumns: 4,
  wideBreakpoint: 600,
  aspectRatio: 1.5,
  gap: 18,
  margin: 18,
  cardRadius: 14,
  rimWidth: 10,
  activeScale: 1.07,
  tailInset: 22,
  tailDelayMs: 90,
  tapSlop: 10,
  inactiveScrim: 'rgba(22, 26, 38, 0.08)',
  shellOptics: {
    glassMode: 'frosted',
    glassMaterial: 'crystal',
    glassBlurRadius: 0,
    glassTint: 'rgba(255, 255, 255, 0.22)',
    bevelWidth: 10,
    refractStrength: 10,
    rimIntensity: 1.55,
  },
};

/** Resolve default fluid-shell tokens for the active appearance. */
export function fluidShellTokens(dark = false, overrides?: Partial<GlassFluidShellTokens>): GlassFluidShellTokens {
  const base = dark ? GLASS_FLUID_SHELL_TOKENS_DARK : GLASS_FLUID_SHELL_TOKENS_LIGHT;
  if (!overrides) return base;
  return {
    ...base,
    ...overrides,
    shellOptics: overrides.shellOptics ? { ...base.shellOptics, ...overrides.shellOptics } : base.shellOptics,
  };
}

/** Curated 2:3 editorial poster palettes inspired by the NeoValdi Sites showroom. */
export const GLASS_FLUID_SHELL_PALETTES: readonly GlassFluidShellPalette[] = [
  {
    name: 'halden',
    background: '#d8a67b',
    backgroundEnd: '#9e663d',
    ink: '#1c140e',
    muted: 'rgba(28, 20, 14, 0.68)',
    accent: '#c45b2c',
    pillBackground: '#1c140e',
    pillInk: '#f8efe6',
    light: '#ff8a55',
    tint: '#1f7d80',
  },
  {
    name: 'noct',
    background: '#161820',
    backgroundEnd: '#090a0f',
    ink: '#f5f6fa',
    muted: 'rgba(245, 246, 250, 0.68)',
    accent: '#ff6a2b',
    pillBackground: '#f5f6fa',
    pillInk: '#11131a',
    light: '#ff5a1c',
    tint: '#3b2230',
  },
  {
    name: 'petale',
    background: '#c97c93',
    backgroundEnd: '#6e2340',
    ink: '#fff7fa',
    muted: 'rgba(255, 247, 250, 0.76)',
    accent: '#ff9ab8',
    pillBackground: '#fff7fa',
    pillInk: '#5c1833',
    light: '#ff5f8d',
    tint: '#8a1546',
  },
  {
    name: 'orbita',
    background: '#2a2254',
    backgroundEnd: '#100d24',
    ink: '#f3f1ff',
    muted: 'rgba(243, 241, 255, 0.70)',
    accent: '#a78bfa',
    pillBackground: '#f3f1ff',
    pillInk: '#1d1642',
    light: '#8a5cff',
    tint: '#e07a4a',
  },
  {
    name: 'citra',
    background: '#b7d458',
    backgroundEnd: '#6d9b2c',
    ink: '#17230a',
    muted: 'rgba(23, 35, 10, 0.68)',
    accent: '#2c5a10',
    pillBackground: '#17230a',
    pillInk: '#f4fae0',
    light: '#a6e02c',
    tint: '#0f7a45',
  },
  {
    name: 'sable',
    background: '#5e5078',
    backgroundEnd: '#b86842',
    ink: '#fff8f2',
    muted: 'rgba(255, 248, 242, 0.76)',
    accent: '#ffd8a8',
    pillBackground: '#fff8f2',
    pillInk: '#2f2136',
    light: '#ff7a4a',
    tint: '#4a3f9a',
  },
  {
    name: 'fluxa',
    background: '#d9dde8',
    backgroundEnd: '#a5b2cc',
    ink: '#161b26',
    muted: 'rgba(22, 27, 38, 0.66)',
    accent: '#4f6bff',
    pillBackground: '#161b26',
    pillInk: '#f4f6fb',
    light: '#8fa2ff',
    tint: '#e58fd0',
  },
  {
    name: 'ambre',
    background: '#c98a52',
    backgroundEnd: '#733817',
    ink: '#1f1208',
    muted: 'rgba(31, 18, 8, 0.72)',
    accent: '#ffbd69',
    pillBackground: '#1f1208',
    pillInk: '#fff2e2',
    light: '#ff9c3a',
    tint: '#9a3d14',
  },
  {
    name: 'kiln',
    background: '#eef2f9',
    backgroundEnd: '#cfd9ec',
    ink: '#1c2436',
    muted: 'rgba(28, 36, 54, 0.66)',
    accent: '#3f6cff',
    pillBackground: '#1c2436',
    pillInk: '#f5f8ff',
    light: '#3f6cff',
    tint: '#9cc4ff',
  },
];

/** Deterministically pick an editorial palette from a stable item id or title. */
export function fluidShellPaletteFor(seed: string): GlassFluidShellPalette {
  let hash = 2166136261;
  for (let i = 0; i < seed.length; i++) {
    hash ^= seed.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const index = (hash >>> 0) % GLASS_FLUID_SHELL_PALETTES.length;
  return GLASS_FLUID_SHELL_PALETTES[index]!;
}

/** Compute the responsive grid geometry for `itemCount` cards inside `viewportWidth`. */
export function computeFluidShellGridLayout(
  viewportWidth: number,
  itemCount: number,
  tokens: GlassFluidShellTokens,
  overrides?: { columns?: number; topPadding?: number; bottomPadding?: number },
): GlassFluidShellGridLayout {
  const safeWidth = Math.max(200, viewportWidth);
  const autoColumns = safeWidth >= tokens.wideBreakpoint ? tokens.wideColumns : tokens.columns;
  const columns = Math.max(1, overrides?.columns ?? autoColumns);
  const rows = itemCount > 0 ? Math.ceil(itemCount / columns) : 0;
  const { margin, gap, aspectRatio, rimWidth, activeScale } = tokens;
  const cellWidth = Math.max(64, (safeWidth - margin * 2 - gap * (columns - 1)) / columns);
  const cellHeight = Math.round(cellWidth * aspectRatio);
  const bleedY = Math.ceil(((activeScale - 1) * cellHeight) / 2 + rimWidth);
  const topPadding = overrides?.topPadding ?? bleedY + 4;
  const bottomPadding = overrides?.bottomPadding ?? bleedY + 8;
  const contentHeight = rows > 0 ? rows * cellHeight + (rows - 1) * gap : 0;
  return {
    viewportWidth: safeWidth,
    columns,
    rows,
    cellWidth,
    cellHeight,
    gap,
    margin,
    topPadding,
    bottomPadding,
    totalHeight: topPadding + contentHeight + bottomPadding,
  };
}

/** Exact resting rectangle of item `index` in wall-local coordinates. */
export function fluidShellCellRect(layout: GlassFluidShellGridLayout, index: number): GlassFluidShellRect {
  const col = index % layout.columns;
  const row = Math.floor(index / layout.columns);
  return {
    left: layout.margin + col * (layout.cellWidth + layout.gap),
    top: layout.topPadding + row * (layout.cellHeight + layout.gap),
    width: layout.cellWidth,
    height: layout.cellHeight,
  };
}

/** Hit-test wall-local `(x, y)` to the nearest valid item index `[0, itemCount - 1]`. */
export function fluidShellIndexAt(
  layout: GlassFluidShellGridLayout,
  itemCount: number,
  x: number,
  y: number,
): number {
  if (itemCount <= 0) return 0;
  const col = clamp(
    Math.floor((x - layout.margin + layout.gap / 2) / (layout.cellWidth + layout.gap)),
    0,
    layout.columns - 1,
  );
  const row = clamp(
    Math.floor((y - layout.topPadding + layout.gap / 2) / (layout.cellHeight + layout.gap)),
    0,
    Math.max(0, layout.rows - 1),
  );
  return clamp(row * layout.columns + col, 0, itemCount - 1);
}

/** Outer bounding rectangle of the continuous glass shell wrapping a scaled active card. */
export function fluidShellRectAround(
  cell: GlassFluidShellRect,
  tokens: Pick<GlassFluidShellTokens, 'activeScale' | 'rimWidth'>,
): GlassFluidShellRect {
  const wider = ((tokens.activeScale - 1) * cell.width) / 2 + tokens.rimWidth;
  const taller = ((tokens.activeScale - 1) * cell.height) / 2 + tokens.rimWidth;
  return {
    left: cell.left - wider,
    top: cell.top - taller,
    width: cell.width + wider * 2,
    height: cell.height + taller * 2,
  };
}

/** Resting rectangle of the trailing glass piece, inset inside the shell so it adds nothing to the outline. */
export function fluidShellTailRect(
  shell: GlassFluidShellRect,
  tokens: Pick<GlassFluidShellTokens, 'tailInset'>,
): GlassFluidShellRect {
  const inset = Math.min(tokens.tailInset, Math.max(0, Math.min(shell.width, shell.height) / 2 - 4));
  return {
    left: shell.left + inset,
    top: shell.top + inset,
    width: shell.width - inset * 2,
    height: shell.height - inset * 2,
  };
}
