import { GLASS_METRICS } from './GlassMetrics';
import { GlassTheme } from './GlassTheme';

/** One measure of a chart: its name and a value at each place along the chart. */
export interface GlassChartSeries {
  /** What the legend and a screen reader call it. */
  name: string;
  /** One value for each of the chart's labels. `undefined` is a place nothing is known of: a gap, not a zero. */
  values: readonly (number | undefined)[];
  /** Replaces the colour the theme has for the series' place, for one that means something: `theme.destructive`. */
  color?: string;
}

/** One part of a whole. */
export interface GlassChartSlice {
  name: string;
  /** Zero or more. */
  value: number;
  /** Replaces the colour the theme has for the slice's place. */
  color?: string;
}

/** The range a chart shows and the values it draws a line at, all of them round, from the least to the greatest. */
export interface GlassChartScale {
  min: number;
  max: number;
  ticks: readonly number[];
}

export interface GlassPoint {
  x: number;
  y: number;
}

/**
 * The colour of the series at `index`: the theme's own for that place. A series past the last of
 * them is drawn in the colour of secondary text, and not in another's.
 */
export function chartColor(theme: GlassTheme, index: number, own?: string): string {
  return own ?? theme.series[index] ?? theme.secondaryText;
}

/** The least of 1, 2, 2.5, 5 and 10 times a power of ten that is no less than `rough`. */
function roundStep(rough: number): number {
  const power = Math.pow(10, Math.floor(Math.log(rough) / Math.LN10 + 1e-9));
  const share = rough / power;
  const step = [1, 2, 2.5, 5, 10].find(candidate => share <= candidate + 1e-9) ?? 10;
  return step * power;
}

/**
 * The scale that holds every value from `least` to `greatest` in about `intervals` equal steps of
 * a round number. With `fromZero` it reaches zero whatever the values are, as it has to where the
 * length of a mark says how much it stands for.
 */
export function chartScale(least: number, greatest: number, fromZero: boolean, intervals = 3): GlassChartScale {
  let low = Number.isFinite(least) ? least : 0;
  let high = Number.isFinite(greatest) ? greatest : 0;
  if (fromZero) {
    low = Math.min(low, 0);
    high = Math.max(high, 0);
  }
  if (high - low <= Math.abs(high) * 1e-9) {
    // One value, or none: it is given room on the side away from zero, and on both sides where zero is not shown.
    const room = Math.abs(high) > 0 ? Math.abs(high) / 2 : 1;
    low -= fromZero && low >= 0 ? 0 : room;
    high += fromZero && high <= 0 && low < 0 ? 0 : room;
  }
  const step = roundStep((high - low) / intervals);
  const first = Math.floor(low / step + 1e-9);
  const last = Math.ceil(high / step - 1e-9);
  const ticks: number[] = [];
  for (let place = first; place <= last; place++) {
    // Adding the step up would leave 0.30000000000000004.
    ticks.push(Number((place * step).toPrecision(12)));
  }
  return { min: ticks[0], max: ticks[ticks.length - 1], ticks };
}

/** The least and the greatest value of `series`; both 0 when there is none. */
export function chartExtent(series: readonly GlassChartSeries[]): { least: number; greatest: number } {
  let least = Infinity;
  let greatest = -Infinity;
  for (const { values } of series) {
    for (const value of values) {
      if (value !== undefined) {
        least = Math.min(least, value);
        greatest = Math.max(greatest, value);
      }
    }
  }
  return least <= greatest ? { least, greatest } : { least: 0, greatest: 0 };
}

/** A piece of a stacked bar: the values it runs between, and whether it is the outermost on its side of zero. */
export interface GlassStackPiece {
  from: number;
  to: number;
  outermost: boolean;
}

/** The pieces of the bar at `place` when the series stand on each other, one for each series: positive ones up from zero, negative ones down. */
export function stackAt(series: readonly GlassChartSeries[], place: number): GlassStackPiece[] {
  let up = 0;
  let down = 0;
  const pieces = series.map(({ values }) => {
    const value = values[place] ?? 0;
    const from = value < 0 ? down : up;
    if (value < 0) {
      down += value;
    } else {
      up += value;
    }
    return { from, to: from + value, outermost: false };
  });
  for (const end of [up, down]) {
    if (end !== 0) {
      // The last that has any length: a piece of nothing after it ends at the same value.
      const outer = pieces.find(piece => piece.to === end && piece.to !== piece.from);
      if (outer !== undefined) {
        outer.outermost = true;
      }
    }
  }
  return pieces;
}

/** The least and the greatest end of the bars `stackAt` makes of `series` at `count` places. */
export function stackExtent(series: readonly GlassChartSeries[], count: number): { least: number; greatest: number } {
  let least = 0;
  let greatest = 0;
  for (let place = 0; place < count; place++) {
    for (const { to } of stackAt(series, place)) {
      least = Math.min(least, to);
      greatest = Math.max(greatest, to);
    }
  }
  return { least, greatest };
}

/** A number as a chart writes it unless it is told otherwise: in full up to 9,999, and then `12.9K`, `4.2M`. */
export function chartNumber(value: number): string {
  const size = Math.abs(value);
  for (const [unit, sign] of [
    [1e9, 'B'],
    [1e6, 'M'],
    [1e4, 'K'],
  ] as const) {
    if (size >= unit) {
      return `${Number((value / (sign === 'K' ? 1e3 : unit)).toFixed(1))}${sign}`;
    }
  }
  const [whole, fraction] = String(Number(value.toFixed(2))).split('.');
  return whole.replace(/\B(?=(\d{3})+$)/g, ',') + (fraction === undefined ? '' : `.${fraction}`);
}

/**
 * About how wide `text` is in the system font at `fontSize`, and rather more than less: enough to
 * leave room for a label before it is drawn. A character of an ideographic script is as wide as it is high.
 */
export function textRoom(text: string, fontSize: number): number {
  let width = 0;
  for (let i = 0; i < text.length; i++) {
    width += text.charCodeAt(i) >= 0x2e80 ? 1.04 : 0.66;
  }
  return Math.ceil(width * fontSize);
}

/**
 * Which of `count` labels `room` points wide show under places `slot` points apart without
 * touching: every one, every second, and so on, counted back from the last, which always does.
 */
export function shownLabels(count: number, room: number, slot: number): number[] {
  const every = slot > 0 ? Math.max(1, Math.ceil((room + GLASS_METRICS.spacing.gap) / slot)) : count;
  const shown: number[] = [];
  for (let place = count - 1; place >= 0; place -= every) {
    shown.unshift(place);
  }
  return shown;
}

/** The place under `x` on a chart `width` points wide with `count` of them, each in the middle of an equal share. */
export function placeAt(x: number, width: number, count: number): number | undefined {
  return count > 0 && width > 0 ? Math.max(0, Math.min(count - 1, Math.floor((x / width) * count))) : undefined;
}

/** Into how many straight parts a curve between two points is cut: one for every so many points it runs. */
const CURVE_PART = 3;

/**
 * The line through `points`, which run from left to right. A `smooth` one is a curve that never
 * goes above or below the two points it is between (a monotone cubic, Fritsch and Carlson 1980),
 * so it shows no peak that is not in the values.
 */
export function chartCurve(points: readonly GlassPoint[], smooth: boolean): GlassPoint[] {
  if (!smooth || points.length < 3) {
    return points.slice();
  }
  const slopes: number[] = [];
  for (let i = 1; i < points.length; i++) {
    slopes.push((points[i].y - points[i - 1].y) / (points[i].x - points[i - 1].x));
  }
  const tangents = points.map((_, i) => {
    if (i === 0 || i === points.length - 1) {
      return slopes[i === 0 ? 0 : i - 1];
    }
    return slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2;
  });
  slopes.forEach((slope, i) => {
    if (slope === 0) {
      tangents[i] = tangents[i + 1] = 0;
      return;
    }
    const size = Math.hypot(tangents[i] / slope, tangents[i + 1] / slope);
    if (size > 3) {
      tangents[i] *= 3 / size;
      tangents[i + 1] *= 3 / size;
    }
  });
  const curve: GlassPoint[] = [points[0]];
  for (let i = 1; i < points.length; i++) {
    const from = points[i - 1];
    const to = points[i];
    const run = to.x - from.x;
    const parts = Math.max(1, Math.ceil(Math.hypot(run, to.y - from.y) / CURVE_PART));
    for (let part = 1; part <= parts; part++) {
      const t = part / parts;
      const t2 = t * t;
      const t3 = t2 * t;
      curve.push({
        x: from.x + run * t,
        y:
          (2 * t3 - 3 * t2 + 1) * from.y +
          (t3 - 2 * t2 + t) * run * tangents[i - 1] +
          (3 * t2 - 2 * t3) * to.y +
          (t3 - t2) * run * tangents[i],
      });
    }
  }
  return curve;
}

/**
 * `line` in pieces none of which is wider or higher than `most` points, each beginning where the
 * last one ended. The engine draws a path at no more than so many pixels across and enlarges it
 * beyond that, so a line in one piece across a wide chart would be blurred.
 */
export function linePieces(line: readonly GlassPoint[], most: number): GlassPoint[][] {
  const pieces: GlassPoint[][] = [];
  let piece: GlassPoint[] = [];
  let [left, right, top, bottom] = [0, 0, 0, 0];
  const begin = (point: GlassPoint): void => {
    piece = [point];
    left = right = point.x;
    top = bottom = point.y;
  };
  const add = (point: GlassPoint): void => {
    const reaches =
      Math.max(right, point.x) - Math.min(left, point.x) > most || Math.max(bottom, point.y) - Math.min(top, point.y) > most;
    if (reaches && piece.length > 1) {
      pieces.push(piece);
      begin(piece[piece.length - 1]);
    }
    piece.push(point);
    left = Math.min(left, point.x);
    right = Math.max(right, point.x);
    top = Math.min(top, point.y);
    bottom = Math.max(bottom, point.y);
  };
  line.forEach((point, index) => {
    if (index === 0) {
      begin(point);
      return;
    }
    // A straight run longer than a piece is cut too.
    const from = line[index - 1];
    const parts = Math.max(1, Math.ceil(Math.max(Math.abs(point.x - from.x), Math.abs(point.y - from.y)) / most));
    for (let part = 1; part <= parts; part++) {
      add({ x: from.x + ((point.x - from.x) * part) / parts, y: from.y + ((point.y - from.y) * part) / parts });
    }
  });
  if (piece.length > 0) {
    pieces.push(piece);
  }
  return pieces;
}

/** The runs of places of `values` with nothing missing in them. */
export function knownRuns(values: readonly (number | undefined)[]): { place: number; value: number }[][] {
  const runs: { place: number; value: number }[][] = [];
  let run: { place: number; value: number }[] = [];
  values.forEach((value, place) => {
    if (value !== undefined) {
      run.push({ place, value });
    } else if (run.length > 0) {
      runs.push(run);
      run = [];
    }
  });
  if (run.length > 0) {
    runs.push(run);
  }
  return runs;
}

/** An arc of a ring, in radians clockwise from the top. */
export interface GlassArc {
  start: number;
  sweep: number;
}

/** The arcs of `values` around a ring, each as long as its share of their sum. A value of nothing has none. */
export function ringArcs(values: readonly number[]): GlassArc[] {
  const sum = values.reduce((total, value) => total + Math.max(0, value), 0);
  let start = 0;
  return values.map(value => {
    const sweep = sum > 0 && value > 0 ? (value / sum) * Math.PI * 2 : 0;
    const arc = { start, sweep };
    start += sweep;
    return arc;
  });
}

/** How far around one straight part of a ring's edge goes: at the size of a chart no eye tells it from a circle. */
const ARC_PART = Math.PI / 60;

/**
 * The outline of the part of a ring that `arc` is, in a square with the side `outer * 2`, half of
 * `gap` points short of either end. The ends are parallel to the neighbours', so the space
 * between two is as wide at the hole as it is outside. A part with no room for its gaps is a hair.
 */
export function ringSector({ start, sweep }: GlassArc, outer: number, inner: number, gap: number): GlassPoint[] {
  const edge = (radius: number): GlassPoint[] => {
    const inset = Math.min(gap / 2 / radius, sweep * 0.45);
    const length = sweep - inset * 2;
    const parts = Math.max(1, Math.ceil(length / ARC_PART));
    return Array.from({ length: parts + 1 }, (_, part) => {
      const angle = start + inset + (length * part) / parts;
      return { x: outer + Math.sin(angle) * radius, y: outer - Math.cos(angle) * radius };
    });
  };
  return [...edge(outer), ...edge(inner).reverse()];
}

/**
 * Which of `values` a touch at `x`, `y` from the middle of a ring is on, by its angle, when it is
 * between `inner` and `outer` from the middle.
 */
export function sliceAt(values: readonly number[], x: number, y: number, inner: number, outer: number): number | undefined {
  const distance = Math.hypot(x, y);
  const sum = values.reduce((total, value) => total + Math.max(0, value), 0);
  if (distance < inner || distance > outer || sum <= 0) {
    return undefined;
  }
  const turn = (Math.atan2(x, -y) / (Math.PI * 2) + 1) % 1;
  let reached = 0;
  for (let index = 0; index < values.length; index++) {
    reached += Math.max(0, values[index]) / sum;
    if (turn < reached) {
      return index;
    }
  }
  return undefined;
}

/**
 * `slices` with no more than `most` of them: the ones after the first `most - 1`, which the app
 * has put in order, gathered into one called `rest`.
 */
export function gatheredSlices(slices: readonly GlassChartSlice[], most: number, rest: string): GlassChartSlice[] {
  if (slices.length <= most) {
    return slices.slice();
  }
  const value = slices.slice(most - 1).reduce((total, slice) => total + Math.max(0, slice.value), 0);
  return [...slices.slice(0, most - 1), { name: rest, value }];
}

/**
 * The place a chart's reading goes to from `place` after `move`, one of `valueMoveOf`. With none
 * read yet, a step is the last place: what a chart is read for first.
 */
export function movedPlace(place: number | undefined, move: number | 'least' | 'most', count: number): number {
  if (move === 'least') {
    return 0;
  }
  if (move === 'most' || place === undefined) {
    return count - 1;
  }
  return Math.max(0, Math.min(count - 1, place + move));
}
