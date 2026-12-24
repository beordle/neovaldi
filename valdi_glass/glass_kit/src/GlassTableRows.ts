/**
 * What a table works out about its rows: which of them are built, and in what order they come.
 */

/** A column of a table whose rows are of type `Row`. */
export interface GlassTableColumn<Row> {
  /** Tells the column from every other. */
  id: string;
  title: string;
  /** What a row shows in the column. */
  text: (row: Row) => string;
  /** A fixed width in points. Leave out for a column that shares what the fixed ones leave. */
  width?: number;
  /** How much of what is left a column without a `width` takes, next to the others like it. Defaults to 1. */
  flex?: number;
  /** Where the text sits: `end` for numbers, so that their digits line up. Defaults to `start`. */
  align?: 'start' | 'end';
  /** Shows the text in the secondary colour. Defaults to false. */
  secondary?: boolean;
  /** The order of two rows in the column, smallest first. Given it, the column can be sorted by its header. */
  compare?: (a: Row, b: Row) => number;
}

/** The column a table is sorted by, and which way. */
export interface GlassTableSort {
  column: string;
  descending: boolean;
}

/** The sort a tap on a column's header asks for: by that column, smallest first, or the other way if it is by that column already. */
export function nextSort(current: GlassTableSort | undefined, column: string): GlassTableSort {
  return { column, descending: current !== undefined && current.column === column && !current.descending };
}

/**
 * The rows in the order `sort` asks for, as a new array; `rows` itself when there is no sort or
 * its column has no order. Equal rows stay in the order they were in, both ways.
 */
export function sortedRows<Row>(
  rows: readonly Row[],
  columns: readonly GlassTableColumn<Row>[],
  sort: GlassTableSort | undefined,
): readonly Row[] {
  const compare = sort === undefined ? undefined : columns.find(column => column.id === sort.column)?.compare;
  if (sort === undefined || compare === undefined) {
    return rows;
  }
  const way = sort.descending ? -1 : 1;
  return rows
    .map((row, index) => ({ row, index }))
    .sort((a, b) => way * compare(a.row, b.row) || a.index - b.index)
    .map(({ row }) => row);
}

/** The rows of a table that are built: from `first` up to but not including `end`. */
export interface GlassRowWindow {
  first: number;
  end: number;
}

/** The window moves by this many rows at a time, so that most of a scroll builds nothing. */
const WINDOW_STEP = 4;

/**
 * The rows to have built while a list of `count` rows, each `rowHeight` high, is scrolled to
 * `offset` and shows `viewport` points: those that show, and half as many again to each side, so
 * that a row is there before it is scrolled to. The size of the window depends on the viewport
 * and not on `count`.
 */
export function rowWindow(offset: number, viewport: number, rowHeight: number, count: number): GlassRowWindow {
  const shown = Math.ceil(viewport / rowHeight) + 1;
  const spare = Math.ceil(shown / 2);
  // A list pulled past its end shows its last rows still.
  const top = Math.max(0, Math.min(offset, count * rowHeight - viewport));
  const first = Math.floor((Math.floor(top / rowHeight) - spare) / WINDOW_STEP) * WINDOW_STEP;
  const size = Math.ceil((shown + spare * 2) / WINDOW_STEP + 1) * WINDOW_STEP;
  return { first: Math.max(0, first), end: Math.max(0, Math.min(count, first + size)) };
}
