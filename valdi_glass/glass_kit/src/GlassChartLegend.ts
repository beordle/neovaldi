import { textRoom } from './GlassChart';
import { GLASS_METRICS } from './GlassMetrics';

const { spacing, type } = GLASS_METRICS;
const LABEL_SIZE = GLASS_METRICS.base.typeSize - 1;

/** The mark of a series beside its name, and the space after it. */
export const LEGEND_MARK = GLASS_METRICS.space(2);
export const LEGEND_ROW = type.label.height;
/** Between two entries of a row. */
const ENTRY_GAP = spacing.cardGap;

export interface GlassLegendEntry {
  name: string;
  /** The longest value it will ever show, which is what it keeps room for: an entry does not move as the reading does. */
  widest: string;
}

/** Where each entry of a legend `width` points wide begins, row after row, and how many rows that takes. */
export function legendPlaces(entries: readonly GlassLegendEntry[], width: number): { places: { left: number; row: number; width: number }[]; rows: number } {
  let left = 0;
  let row = 0;
  const places = entries.map(({ name, widest }) => {
    const wants = LEGEND_MARK + spacing.rowGap + textRoom(name, LABEL_SIZE) + spacing.rowGap + textRoom(widest, LABEL_SIZE);
    const takes = Math.min(wants, width);
    if (left > 0 && left + takes > width) {
      left = 0;
      row++;
    }
    const place = { left, row, width: takes };
    left += takes + ENTRY_GAP;
    return place;
  });
  return { places, rows: entries.length === 0 ? 0 : row + 1 };
}
