import {
  chartCurve,
  chartExtent,
  chartNumber,
  chartScale,
  gatheredSlices,
  knownRuns,
  linePieces,
  movedPlace,
  placeAt,
  ringArcs,
  ringSector,
  shownLabels,
  sliceAt,
  stackAt,
  stackExtent,
} from 'glass_kit/src/GlassChart';
import 'jasmine/src/jasmine';

describe('chartScale', () => {
  it('ends on round numbers that hold every value', () => {
    expect(chartScale(12, 287, true).ticks).toEqual([0, 100, 200, 300]);
    expect(chartScale(61.2, 64.9, false).ticks).toEqual([60, 62, 64, 66]);
    expect(chartScale(0.02, 0.29, true).ticks).toEqual([0, 0.1, 0.2, 0.3]);
  });

  it('holds values on both sides of zero, and zero itself', () => {
    const { min, max, ticks } = chartScale(-35, 80, true);
    expect(min).not.toBeGreaterThan(-35);
    expect(max).not.toBeLessThan(80);
    expect(ticks).toContain(0);
  });

  it('has a height where the values have none', () => {
    for (const [value, fromZero] of [[0, true], [0, false], [40, true], [40, false], [-40, true]] as const) {
      const { min, max } = chartScale(value, value, fromZero);
      expect(max).toBeGreaterThan(min);
      expect(min <= value && value <= max).toBe(true);
    }
    expect(chartScale(40, 40, true).min).toBe(0);
    expect(chartScale(-40, -40, true).max).toBe(0);
  });
});

describe('chart values', () => {
  it('leaves out what is not known', () => {
    expect(chartExtent([{ name: 'a', values: [3, undefined, 9] }, { name: 'b', values: [undefined, -1] }])).toEqual({ least: -1, greatest: 9 });
    expect(chartExtent([])).toEqual({ least: 0, greatest: 0 });
    expect(knownRuns([1, undefined, 2, 3, undefined]).map(run => run.map(({ place }) => place))).toEqual([[0], [2, 3]]);
  });

  it('stacks up from zero and down from it, and knows the outer ends', () => {
    const series = [
      { name: 'a', values: [2] },
      { name: 'b', values: [-3] },
      { name: 'c', values: [5] },
      { name: 'd', values: [0] },
    ];
    expect(stackAt(series, 0)).toEqual([
      { from: 0, to: 2, outermost: false },
      { from: 0, to: -3, outermost: true },
      { from: 2, to: 7, outermost: true },
      { from: 7, to: 7, outermost: false },
    ]);
    expect(stackExtent(series, 1)).toEqual({ least: -3, greatest: 7 });
  });

  it('writes numbers in full and then for short', () => {
    expect([0, 1284, -9999, 12900, 4200000, 3.14159].map(chartNumber)).toEqual(['0', '1,284', '-9,999', '12.9K', '4.2M', '3.14']);
  });
});

describe('the places of a chart', () => {
  it('shows the labels there is room for, always the last', () => {
    expect(shownLabels(5, 20, 40)).toEqual([0, 1, 2, 3, 4]);
    expect(shownLabels(12, 20, 15)).toEqual([1, 3, 5, 7, 9, 11]);
    expect(shownLabels(3, 20, 0)).toEqual([2]);
  });

  it('finds the place under a finger, and the end place past an end', () => {
    expect([-5, 0, 49, 50, 99, 140].map(x => placeAt(x, 100, 2))).toEqual([0, 0, 0, 1, 1, 1]);
    expect(placeAt(10, 0, 4)).toBeUndefined();
    expect(placeAt(10, 100, 0)).toBeUndefined();
  });

  it('moves the reading and stops at the ends', () => {
    expect(movedPlace(undefined, -1, 7)).toBe(6);
    expect(movedPlace(6, 1, 7)).toBe(6);
    expect(movedPlace(3, -1, 7)).toBe(2);
    expect(movedPlace(3, 'least', 7)).toBe(0);
  });
});

describe('the line of a chart', () => {
  const points = [0, 30, 28, 80, 80, 10].map((y, index) => ({ x: index * 40, y }));

  it('goes through every point and past none of them', () => {
    const curve = chartCurve(points, true);
    for (const point of points) {
      expect(curve.some(({ x, y }) => Math.abs(x - point.x) < 1e-6 && Math.abs(y - point.y) < 1e-6)).toBe(true);
    }
    for (const { x, y } of curve) {
      const at = Math.min(points.length - 2, Math.floor(x / 40));
      const [low, high] = [points[at].y, points[at + 1].y].sort((a, b) => a - b);
      expect(y).toBeGreaterThan(low - 1e-6);
      expect(y).toBeLessThan(high + 1e-6);
    }
  });

  it('is cut into pieces that join and are no larger than asked', () => {
    const pieces = linePieces([{ x: 0, y: 0 }, { x: 500, y: 20 }, { x: 510, y: 400 }], 150);
    expect(pieces[0][0]).toEqual({ x: 0, y: 0 });
    pieces.forEach((piece, index) => {
      const [xs, ys] = [piece.map(({ x }) => x), piece.map(({ y }) => y)];
      expect(Math.max(...xs) - Math.min(...xs)).toBeLessThan(150.001);
      expect(Math.max(...ys) - Math.min(...ys)).toBeLessThan(150.001);
      if (index > 0) {
        expect(piece[0]).toEqual(pieces[index - 1][pieces[index - 1].length - 1]);
      }
    });
    const last = pieces[pieces.length - 1];
    expect(last[last.length - 1]).toEqual({ x: 510, y: 400 });
  });
});

describe('a ring', () => {
  it('gives each value its share, and a value of nothing no arc', () => {
    const arcs = ringArcs([1, 0, 3]);
    expect(arcs[0].sweep).toBeCloseTo(Math.PI / 2, 6);
    expect(arcs[1].sweep).toBe(0);
    expect(arcs[2].start).toBeCloseTo(Math.PI / 2, 6);
    expect(ringArcs([0, 0]).every(({ sweep }) => sweep === 0)).toBe(true);
  });

  it('draws its parts inside the ring and as far apart at the hole as outside', () => {
    const [first, second] = ringArcs([1, 1]).map(arc => ringSector(arc, 50, 40, 4));
    for (const { x, y } of [...first, ...second]) {
      const distance = Math.hypot(x - 50, y - 50);
      expect(distance > 39.9 && distance < 50.1).toBe(true);
    }
    // Where the first ends and the second begins, at the bottom.
    const [outer, inner] = [first[first.length / 2 - 1], first[first.length / 2]];
    expect(outer.x - 50).toBeCloseTo(2, 1);
    expect(inner.x - 50).toBeCloseTo(2, 1);
    expect(50 - second[0].x).toBeCloseTo(2, 1);
  });

  it('finds the slice under a touch, and none in the hole or outside', () => {
    const at = (x: number, y: number): number | undefined => sliceAt([1, 1, 2], x, y, 10, 30);
    expect(at(14, -14)).toBe(0);
    expect(at(14, 14)).toBe(1);
    expect(at(-20, 0)).toBe(2);
    expect(at(2, 2)).toBeUndefined();
    expect(at(40, 0)).toBeUndefined();
  });

  it('gathers what is past the last colour into one slice', () => {
    const slices = [5, 4, 3, 2, 1].map(value => ({ name: String(value), value }));
    expect(gatheredSlices(slices, 3, 'rest')).toEqual([slices[0], slices[1], { name: 'rest', value: 6 }]);
    expect(gatheredSlices(slices, 5, 'rest')).toEqual(slices);
  });
});
