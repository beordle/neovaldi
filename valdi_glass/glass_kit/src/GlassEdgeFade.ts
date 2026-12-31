import { blurredColor, leastPassing, oklchOf, renderedOver, withAlpha } from './GlassColor';

export type GlassEdgeFadeEdge = 'top' | 'bottom';

/**
 * What scrolls under a bar is blurred the way the system does it, as measured on the genuine one
 * under a navigation bar. Under a tab bar, a toolbar or a search field at the bottom that one has
 * nothing, measured too: what scrolls is sharp around their glass to the end of the window. So no
 * component puts this there by itself. An app that wants it at the bottom has the top mirrored.
 * `valdi_swiftui` draws the same with `EdgeBlur` (Sources/SwiftUI/API/ScrollView.swift, at the end),
 * where the numbers are written again, since Swift and TSX cannot share them. Change both:
 * `GlassEdgeFade.spec.ts` compares them.
 */
export const GLASS_EDGE_BLUR = {
  /** How far something has to be scrolled under the bar before anything is there, in points. */
  start: 0.5,
  /** The blur at its full strength, as a mip level. */
  maxLod: 3,
  /** How much of the page's own background colour lies over the blur, where that is one colour (`wallpaperVeil`). */
  veil: 0.6,
  /** The share of the height, from the edge, that has all of it. It is gone at the end. */
  full: 0.7,
} as const;

export interface GlassEdgeFadeScrimViewModel {
  /** Which edge of the scroll viewport to blur. */
  readonly edge: GlassEdgeFadeEdge;
  /** Height of the band in points: as far as the bar over it goes. */
  readonly height: number;
  /** Distance from the chosen edge in points (e.g. safe area inset). Defaults to `0`. */
  readonly offset?: number;
  /** How far the band goes on beyond its parent on either side, where the page is wider. Defaults to `0`. */
  readonly outset?: number;
  /**
   * The page's background colour, as an RGB string (e.g. `"245, 247, 253"`) that is laid over the
   * blur at `GLASS_EDGE_BLUR.veil`, or a whole CSS colour that is taken as it is. Defaults to
   * `wallpaperVeil` of the theme's wallpaper.
   */
  readonly tintColor?: string;
  /** Without `tintColor`: a plain dark or a plain light background in place of the theme's wallpaper. */
  readonly dark?: boolean;
  /** Mip level of the blur at its full strength. Defaults to `GLASS_EDGE_BLUR.maxLod`. */
  readonly maxLod?: number;
}

export interface ResolvedEdgeFadeScrim {
  readonly top?: number;
  readonly bottom?: number;
  readonly varBlurGradX0: number;
  readonly varBlurGradY0: number;
  readonly varBlurGradX1: number;
  readonly varBlurGradY1: number;
  readonly varBlurMaxLod: number;
  readonly glassTint: string;
}

/** The band of `GLASS_EDGE_BLUR` over one edge, as `ValdiVariableBlurView` takes it. The bottom is the top mirrored. */
export function resolveEdgeFadeScrim(vm: GlassEdgeFadeScrimViewModel): ResolvedEdgeFadeScrim {
  const { full, maxLod, veil } = GLASS_EDGE_BLUR;
  const isTop = vm.edge === 'top';
  const offset = vm.offset ?? 0;
  const color = vm.tintColor ?? (vm.dark ? '14, 17, 23' : '245, 247, 253');
  const isWhole = color.startsWith('rgba(') || color.startsWith('rgb(') || color.startsWith('#');

  return {
    top: isTop ? offset : undefined,
    bottom: isTop ? undefined : offset,
    varBlurGradX0: 0,
    varBlurGradY0: isTop ? full : 1 - full,
    varBlurGradX1: 0,
    varBlurGradY1: isTop ? 1 : 0,
    varBlurMaxLod: vm.maxLod ?? maxLod,
    glassTint: isWhole ? color : `rgba(${color}, ${veil})`,
  };
}

/** What an eye can just tell apart, as a distance in OKLab. */
const JUST_SEEN = 0.02;

function oklabDistance(a: string, b: string): number {
  const p = oklchOf(a);
  const q = oklchOf(b);
  const across = p.chroma * p.chroma + q.chroma * q.chroma - 2 * p.chroma * q.chroma * Math.cos(((p.hue - q.hue) * Math.PI) / 180);
  return Math.hypot(p.lightness - q.lightness, Math.sqrt(Math.max(0, across)));
}

/**
 * The veil for a page on `wallpaper` (`GlassTheme.wallpaper`), as `tintColor` takes it.
 *
 * It stands for the page's own background, so where nothing is scrolled under it, it must not be
 * seen. The blur takes one colour for its whole width, and nothing else that the engine draws has
 * the colours of the wallpaper across and the fade downwards. So the veil is the colour that the
 * three along that edge blur to, at the measured `veil` where they are alike, and where they differ
 * only as strong as leaves each of them within what an eye can just tell (0.02 in OKLab) of itself:
 * from red to blue that is next to nothing, and the blur does the work alone.
 */
export function wallpaperVeil(wallpaper: readonly number[], edge: GlassEdgeFadeEdge): string {
  const row = (edge === 'top' ? wallpaper.slice(0, 3) : wallpaper.slice(6, 9)).map(rgb => `#${rgb.toString(16).padStart(6, '0')}`);
  const veil = blurredColor(row);
  const isUnseen = (alpha: number): boolean => row.every(color => oklabDistance(renderedOver(withAlpha(veil, alpha), color), color) <= JUST_SEEN);
  const taken = leastPassing(0, GLASS_EDGE_BLUR.veil, less => isUnseen(GLASS_EDGE_BLUR.veil - less));
  return withAlpha(veil, Math.floor((GLASS_EDGE_BLUR.veil - taken) * 1000) / 1000);
}

/**
 * Whether something of a scroll is under the bar at its top and the one at its bottom. Its owner
 * passes on what the `<scroll>` says and shows a `GlassEdgeFadeScrim` where there is; `onChange`
 * comes only when that changes, not with every frame of a scroll.
 */
export class GlassScrolledEdges {
  top = false;
  bottom = false;
  private offset = 0;
  private content = 0;
  private viewport = 0;

  constructor(private readonly onChange: () => void) {}

  /** The scroll is at `offset`. */
  moved(offset: number): void {
    this.offset = offset;
    this.look();
  }

  /** What scrolls is `content` high with its padding, and `viewport` of it shows. Either may be told alone. */
  sized({ content = this.content, viewport = this.viewport }: { content?: number; viewport?: number }): void {
    this.content = content;
    this.viewport = viewport;
    this.look();
  }

  private look(): void {
    const { offset, content, viewport } = this;
    const top = offset >= GLASS_EDGE_BLUR.start;
    const bottom = viewport > 0 && content - viewport - offset >= GLASS_EDGE_BLUR.start;
    if (top !== this.top || bottom !== this.bottom) {
      this.top = top;
      this.bottom = bottom;
      this.onChange();
    }
  }
}
