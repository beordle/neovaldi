import { GlassTableColumn, nextSort, rowWindow, sortedRows } from 'glass_kit/src/GlassTableRows';
import 'jasmine/src/jasmine';

const ROW = 36;
const VIEWPORT = 220;

describe('the rows a table builds', () => {
  it('hold every row that shows, wherever the list is scrolled', () => {
    const count = 1000;
    for (let offset = 0; offset <= count * ROW - VIEWPORT; offset += 7) {
      const { first, end } = rowWindow(offset, VIEWPORT, ROW, count);
      if (first * ROW > offset || end * ROW < offset + VIEWPORT) {
        fail(`rows ${first} to ${end} do not cover ${offset}`);
        return;
      }
    }
    expect(rowWindow(0, VIEWPORT, ROW, count).first).toBe(0);
    expect(rowWindow(count * ROW - VIEWPORT, VIEWPORT, ROW, count).end).toBe(count);
  });

  it('are as many for a million rows as for a hundred', () => {
    const sizeAt = (count: number, offset: number): number => {
      const { first, end } = rowWindow(offset, VIEWPORT, ROW, count);
      return end - first;
    };
    expect(sizeAt(1000000, 18000000)).toBe(sizeAt(100, 1800));
    expect(sizeAt(1000000, 18000000)).toBeLessThan(24);
  });

  it('change only every few rows of a scroll', () => {
    const windows = new Set<string>();
    for (let offset = 3600; offset < 3600 + ROW * 40; offset++) {
      const { first, end } = rowWindow(offset, VIEWPORT, ROW, 1000);
      windows.add(`${first}-${end}`);
    }
    expect(windows.size).toBeLessThan(13);
  });

  it('are the first or the last while the list is pulled past its end, and all of a short one', () => {
    expect(rowWindow(-80, VIEWPORT, ROW, 1000)).toEqual(rowWindow(0, VIEWPORT, ROW, 1000));
    expect(rowWindow(1000 * ROW, VIEWPORT, ROW, 1000)).toEqual(rowWindow(1000 * ROW - VIEWPORT, VIEWPORT, ROW, 1000));
    expect(rowWindow(5000, VIEWPORT, ROW, 3)).toEqual({ first: 0, end: 3 });
    expect(rowWindow(0, VIEWPORT, ROW, 0)).toEqual({ first: 0, end: 0 });
  });
});

describe('the sort of a table', () => {
  interface Process {
    name: string;
    load: number;
  }
  const columns: GlassTableColumn<Process>[] = [
    { id: 'name', title: 'Name', text: row => row.name },
    { id: 'load', title: 'Load', text: row => `${row.load}`, compare: (a, b) => a.load - b.load },
  ];
  const rows: Process[] = [
    { name: 'a', load: 3 },
    { name: 'b', load: 1 },
    { name: 'c', load: 3 },
    { name: 'd', load: 20 },
  ];
  const names = (sorted: readonly Process[]): string => sorted.map(row => row.name).join('');

  it('begins with the smallest and turns around at the second tap', () => {
    const first = nextSort(undefined, 'load');
    expect(first).toEqual({ column: 'load', descending: false });
    expect(nextSort(first, 'load')).toEqual({ column: 'load', descending: true });
    expect(nextSort(nextSort(first, 'load'), 'load')).toEqual(first);
    expect(nextSort({ column: 'load', descending: true }, 'name')).toEqual({ column: 'name', descending: false });
  });

  it('keeps equal rows in their order both ways, and leaves the array it was given alone', () => {
    expect(names(sortedRows(rows, columns, { column: 'load', descending: false }))).toBe('bacd');
    expect(names(sortedRows(rows, columns, { column: 'load', descending: true }))).toBe('dacb');
    expect(names(rows)).toBe('abcd');
  });

  it('is none without a sort, or by a column that has no order', () => {
    expect(sortedRows(rows, columns, undefined)).toBe(rows);
    expect(sortedRows(rows, columns, { column: 'name', descending: false })).toBe(rows);
    expect(sortedRows(rows, columns, { column: 'gone', descending: false })).toBe(rows);
  });
});
