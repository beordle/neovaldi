import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GlassIcon } from './GlassIcon';
import { GlassKeyPress } from './GlassKeys';
import { listMoveOf, movedHighlight } from './GlassListKeys';
import { GlassListScroll } from './GlassListScroll';
import { GLASS_METRICS, touchExtension } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
import { GlassRowWindow, GlassTableColumn, GlassTableSort, nextSort, rowWindow } from './GlassTableRows';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing, type } = GLASS_METRICS;

const HEADER_HEIGHT = height.pill;
const HAIRLINE = 1;
const HEADER_GAP = spacing.rowGap;
/** What the header takes of the table's height, with the line under it. */
const HEADER_EXTENT = HEADER_HEIGHT + HAIRLINE + HEADER_GAP;
const DEFAULT_ROW_HEIGHT = height.compact;
const SORT_ICON_SIZE = 13;
const CLEAR = 'rgba(0,0,0,0)';

export interface GlassTableViewModel<Row> {
  /** Keep the array in a field: another array means other columns, and renders every row again. */
  columns: readonly GlassTableColumn<Row>[];
  /** The rows in the order they are shown. Another array says that the rows changed; one changed in place is not looked at again. */
  rows: readonly Row[];
  /** Tells a row from every other, whatever order the rows are in. */
  rowId: (row: Row) => string;
  /** The height of the whole table, header and all. The rows scroll in what is left. */
  height: number;
  /** Height of a row. Defaults to 36. */
  rowHeight?: number;
  /** The sort the rows are in, which the header shows. */
  sort?: GlassTableSort;
  /** Called with the sort a tapped header asks for. The owner puts the rows in it: `sortedRows`. */
  onSort?: (sort: GlassTableSort) => void;
  /** What a screen reader says of the header the rows are sorted by. */
  ascendingLabel?: string;
  descendingLabel?: string;
  /** The `rowId` of the selected row. */
  selectedId?: string;
  /** Called with a row picked by a tap or a key, and only when it is another one. Without it rows cannot be selected. */
  onSelect?: (id: string, row: Row) => void;
  /** What the table lists, as a screen reader says it. */
  accessibilityLabel: string;
  /** Said in place of the rows when there are none. */
  emptyMessage?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassTableState {
  /** The rows a scroll asked for last, which renders the table again. */
  built?: GlassRowWindow;
}

/**
 * Rows of text in columns, under a header that stays while they scroll. It is flat, for a glass
 * surface, and as wide as its parent.
 *
 * Only the rows that show are built, with some to each side of them, however many there are: the
 * table is as quick to open with a hundred thousand rows as with twenty. A row is let go when it
 * is scrolled far enough away.
 *
 * To the keyboard and to a screen reader the rows of a table with `onSelect` are one control
 * whose value is the selected row: Tab stops at them once, the up and down arrows move the
 * selection by a row, with Shift by what shows, and Home and End take it to the ends.
 */
export class GlassTable<Row = any> extends StatefulComponent<GlassTableViewModel<Row>, GlassTableState> {
  state: GlassTableState = {};

  private readonly themeSource = new GlassThemeSource(this);
  private readonly scroll = new GlassListScroll(this, () => this.onMoved());
  private readonly keys = new GlassFocusKeys(press => this.onKey(press));

  /** The rows that are built. */
  private built: GlassRowWindow = { first: 0, end: 0 };
  /** The selected row in words, and what it was found from. */
  private selection?: { rows: readonly Row[]; id: string | undefined; columns: readonly GlassTableColumn<Row>[]; value: string };

  private get rowHeight(): number {
    return this.viewModel.rowHeight ?? DEFAULT_ROW_HEIGHT;
  }

  private get bodyHeight(): number {
    return Math.max(0, this.viewModel.height - HEADER_EXTENT);
  }

  private currentWindow(): GlassRowWindow {
    return rowWindow(this.scroll.offset, this.bodyHeight, this.rowHeight, this.viewModel.rows.length);
  }

  private onMoved(): void {
    if (this.isDestroyed()) {
      return;
    }
    const next = this.currentWindow();
    if (next.first !== this.built.first || next.end !== this.built.end) {
      this.setState({ built: next });
    }
  }

  private select(row: Row): void {
    const { onSelect, rowId, selectedId } = this.viewModel;
    const id = rowId(row);
    if (id !== selectedId) {
      onSelect?.(id, row);
    }
  }

  private onKey(press: GlassKeyPress): boolean {
    const move = listMoveOf(press);
    if (this.isDestroyed() || move === undefined) {
      return false;
    }
    const { rows, rowId, selectedId } = this.viewModel;
    const page = Math.max(1, Math.floor(this.bodyHeight / this.rowHeight) - 1);
    const current = selectedId === undefined ? -1 : rows.findIndex(row => rowId(row) === selectedId);
    const next = movedHighlight(current, press.shift && typeof move === 'number' ? move * page : move, rows.length, () => true);
    if (next >= 0) {
      this.select(rows[next]);
      this.scroll.show(next * this.rowHeight, this.rowHeight);
    }
    return true;
  }

  /** The selected row in words. */
  private selectionValue(): string {
    const { columns, rows, rowId, selectedId } = this.viewModel;
    const known = this.selection;
    if (known !== undefined && known.rows === rows && known.id === selectedId && known.columns === columns) {
      // A scroll renders the table again and does not look through every row for this.
      return known.value;
    }
    const row = selectedId === undefined ? undefined : rows.find(candidate => rowId(candidate) === selectedId);
    const value = row === undefined ? '' : columns.map(column => `${column.title} ${column.text(row)}`).join(', ');
    this.selection = { rows, id: selectedId, columns, value };
    return value;
  }

  onRender(): void {
    const { columns, rows, rowId, selectedId, onSelect, accessibilityLabel, emptyMessage } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { rowHeight, bodyHeight } = this;
    // Asked again, since the rows may be fewer than when the table was scrolled.
    this.built = this.currentWindow();
    const { first, end } = this.built;
    const selects = onSelect !== undefined;
    <view flexDirection="column" width="100%" height={this.viewModel.height}>
      <view
        key="header"
        flexDirection="row"
        alignItems="center"
        width="100%"
        height={HEADER_HEIGHT}
        paddingLeft={spacing.tilePadding}
        paddingRight={spacing.tilePadding}
      >
        {columns.forEach((column, index) => this.renderHeader(column, index === columns.length - 1, theme))}
      </view>
      <view key="line" height={HAIRLINE} marginBottom={HEADER_GAP} backgroundColor={theme.separator} />
      <view
        key={selects ? 'choice' : 'rows'}
        ref={selects ? this.keys : undefined}
        width="100%"
        height={bodyHeight}
        borderRadius={radius.well}
        // Rows that cannot be picked are only text, and are read as they are.
        accessibilityCategory={selects ? 'input' : undefined}
        accessibilityNavigation={selects ? 'leaf' : undefined}
        accessibilityLabel={selects ? accessibilityLabel : undefined}
        accessibilityValue={selects ? this.selectionValue() : undefined}
      >
        {rows.length === 0 ? (
          <view key="empty" width="100%" height="100%" justifyContent="center" alignItems="center">
            <label {...type.body} value={emptyMessage ?? ''} color={theme.secondaryText} />
          </view>
        ) : (
          <scroll key="scroll" ref={this.scroll.ref} {...this.scroll.handlers} width="100%" height={bodyHeight} bounces={true}>
            <view width="100%" height={rows.length * rowHeight}>
              {rows.slice(first, end).forEach((row, index) => {
                const id = rowId(row);
                const place = first + index;
                <GlassTableRow
                  key={`row-${id}`}
                  row={row}
                  columns={columns}
                  top={place * rowHeight}
                  height={rowHeight}
                  striped={place % 2 === 1}
                  selected={id === selectedId}
                  theme={theme}
                  onTap={selects ? () => this.select(row) : undefined}
                />;
              })}
            </view>
          </scroll>
        )}
      </view>
    </view>;
  }

  private renderHeader(column: GlassTableColumn<Row>, last: boolean, theme: GlassTheme): void {
    const { sort, onSort, ascendingLabel, descendingLabel } = this.viewModel;
    const sorted = sort !== undefined && sort.column === column.id;
    const color = sorted ? theme.primaryText : theme.secondaryText;
    const title = (): void => {
      <label {...type.captionStrong} value={column.title} color={color} numberOfLines={1} flexShrink={1} />;
      if (sorted) {
        <GlassIcon name={sort.descending ? 'arrowDown' : 'arrowUp'} size={SORT_ICON_SIZE} color={color} marginLeft={spacing.rowGap} />;
      }
    };
    if (onSort === undefined || column.compare === undefined) {
      <view key={`title-${column.id}`} {...cellLayout(column, last)} height={HEADER_HEIGHT}>
        {title()}
      </view>;
      return;
    }
    <GlassPressable
      key={`sort-${column.id}`}
      {...cellLayout(column, last)}
      height={HEADER_HEIGHT}
      borderRadius={radius.well}
      touchAreaExtensionTop={touchExtension(HEADER_HEIGHT)}
      touchAreaExtensionBottom={touchExtension(HEADER_HEIGHT)}
      accessibilityLabel={column.title}
      accessibilityValue={sorted ? (sort.descending ? descendingLabel : ascendingLabel) ?? '' : ''}
      onTap={() => onSort(nextSort(this.viewModel.sort, column.id))}
    >
      {title()}
    </GlassPressable>;
  }
}

/** The place of a column's cell in its row: the header's cells and the rows' have the same, so that they line up. */
function cellLayout(column: GlassTableColumn<any>, last: boolean) {
  const fixed = column.width !== undefined;
  return {
    width: column.width,
    flexGrow: fixed ? 0 : column.flex ?? 1,
    flexShrink: fixed ? 0 : 1,
    flexBasis: fixed ? undefined : 0,
    flexDirection: 'row',
    alignItems: 'center',
    // By the direction the layout runs, which a text alignment is not.
    justifyContent: column.align === 'end' ? 'flex-end' : 'flex-start',
    marginRight: last ? 0 : spacing.gap,
  } as const;
}

interface GlassTableRowViewModel {
  row: any;
  columns: readonly GlassTableColumn<any>[];
  top: number;
  height: number;
  striped: boolean;
  selected: boolean;
  theme: GlassTheme;
  onTap?: () => void;
}

/** One row. A component of its own, so that a scroll or a new selection renders only the rows it changes. */
class GlassTableRow extends Component<GlassTableRowViewModel> {
  onRender(): void {
    const { row, columns, top, height: rowHeight, striped, selected, theme, onTap } = this.viewModel;
    const attributes = {
      position: 'absolute',
      left: 0,
      top,
      width: '100%',
      height: rowHeight,
      borderRadius: radius.well,
      backgroundColor: selected ? theme.accentWash : striped ? theme.platterFill : CLEAR,
      flexDirection: 'row',
      alignItems: 'center',
      paddingLeft: spacing.tilePadding,
      paddingRight: spacing.tilePadding,
    } as const;
    const cells = (): void => {
      columns.forEach((column, index) => {
        <view key={column.id} {...cellLayout(column, index === columns.length - 1)} height={rowHeight}>
          <label
            {...(selected ? type.labelStrong : type.label)}
            value={column.text(row)}
            color={column.secondary ? theme.secondaryText : theme.primaryText}
            numberOfLines={1}
            flexShrink={1}
          />
        </view>;
      });
    };
    if (onTap === undefined) {
      <view key="text" {...attributes}>
        {cells()}
      </view>;
      return;
    }
    // The rows are one control, the table's: a press on one leaves the keyboard with it.
    <GlassPressable key="choice" {...attributes} accessibilityNavigation="ignored" onTap={onTap}>
      {cells()}
    </GlassPressable>;
  }
}
