import { colorDistance } from './GlassColor';

/** How many series of a chart have a colour of their own. More than this nobody tells apart: gather the rest into one. */
export const SERIES_COLOR_COUNT = 6;

/**
 * How far apart two colours of a chart have to be (`colorDistance`). `seen` holds for any two of
 * them, and for two that lie side by side so does `colorBlind`, in the eyes of someone who
 * cannot tell red from green. Short of that a chart is read by its legend alone.
 */
export const SERIES_DISTANCE = { seen: 10, beside: 15, colorBlind: 8 } as const;

/** The hues a chart draws on, in the order they are tried: blue, orange, aqua, yellow, magenta, green, violet, red. */
const LIGHT_HUES = ['#257DE0', '#F47230', '#00B894', '#F2A600', '#EE7FAC', '#008A17', '#6A4CE2', '#EC4647'];
const DARK_HUES = ['#338CED', '#E76624', '#00A888', '#D28E05', '#E24D8B', '#0AAC23', '#9887EF', '#EB6263'];

/** How much of the distance asked of any two series `a` and `b` have: 1 or more when it is all there. */
function shareSeen(a: string, b: string): number {
  return colorDistance(a, b) / SERIES_DISTANCE.seen;
}

/** The same for two that lie side by side. */
function shareBeside(a: string, b: string): number {
  return Math.min(
    colorDistance(a, b) / SERIES_DISTANCE.beside,
    colorDistance(a, b, 'protan') / SERIES_DISTANCE.colorBlind,
    colorDistance(a, b, 'deutan') / SERIES_DISTANCE.colorBlind,
  );
}

/**
 * The colours of a chart's series in a theme: its accent first, then the first of the hues, in
 * their order, that are all told apart from it and from each other. `legible` brings a hue to
 * where it stands out from a card. Where no choice of hues is told apart throughout, it is the one
 * whose closest two are furthest apart.
 */
export function seriesColors(accent: string, isLight: boolean, legible: (color: string) => string): string[] {
  const colors = [accent, ...(isLight ? LIGHT_HUES : DARK_HUES).map(legible)];
  const seen = colors.map(a => colors.map(b => shareSeen(a, b)));
  const beside = colors.map(a => colors.map(b => shareBeside(a, b)));
  let best: readonly number[] = [];
  let bestShare = -1;
  // Every order the hues can follow the accent in, until one holds; an order that is already worse
  // than the best is not followed to its end.
  const extend = (order: readonly number[], share: number): boolean => {
    if (order.length === SERIES_COLOR_COUNT) {
      best = order;
      bestShare = share;
      return share >= 1;
    }
    const last = order[order.length - 1];
    for (let next = 1; next < colors.length; next++) {
      if (order.indexOf(next) < 0) {
        const reached = Math.min(share, 1, beside[last][next], ...order.map(place => seen[place][next]));
        if (reached > bestShare && extend([...order, next], reached)) {
          return true;
        }
      }
    }
    return false;
  };
  extend([0], 1);
  return best.map(place => colors[place]);
}
