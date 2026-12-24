import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassAnchorBounds, hangFrom } from './GlassAnchor';
import { GlassMaterial } from './GlassAttributes';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GlassScrollActivity } from './GlassInteraction';
import { listMoveOf, scrollListTo, scrollShowing } from './GlassListKeys';
import { GlassMaterials } from './GlassMaterials';
import { GlassMenuRow } from './GlassMenuRow';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { GlassSelectPresentation, GlassSelectProvider, GlassSelectStore, selectListHeight } from './GlassSelectStore';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing } = GLASS_METRICS;

/** The space between the field and its list. */
const ANCHOR_GAP = spacing.gap;
/** The list is as wide as its field, but not narrower than this. */
const MIN_WIDTH = GLASS_METRICS.space(40);
/** From the top of one row to the top of the next. */
const ROW_STEP = height.menuRow + spacing.rowGap;
/** A longer list shows this many rows, the last by half to say that there are more, and scrolls. */
const MAX_ROWS_SHOWN = 7.5;

export interface GlassSelectHostViewModel {
  /** What the list keeps to the edges of the screen, over and above system UI. `side` defaults to 16, the others to 0. */
  top?: number;
  bottom?: number;
  side?: number;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassSelectHostState {
  width: number;
  height: number;
}

/**
 * Where the list of whichever `GlassSelect` is open shows: one for the app, inside its
 * `GlassSelectProvider`, as the last child of the element that fills the root, so that the list
 * is over everything. While no list is open it takes no touches.
 *
 * The list hangs from its field, as wide as the field, or above it where there is no room
 * underneath, and closes when the screen changes size. All its rows are built as it opens: it
 * is for a choice among tens. For hundreds use a `GlassCommandPalette`, which is searched.
 */
export class GlassSelectHost extends StatefulComponent<GlassSelectHostViewModel, GlassSelectHostState> {
  state: GlassSelectHostState = { width: 0, height: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly lists = new GlassStoreReader<GlassSelectPresentation | undefined, GlassSelectStore>(this, GlassSelectProvider);
  private readonly scrollActivity = new GlassScrollActivity(this);
  private readonly scroll = new ElementRef<ScrollViewInteractive>();
  private scrollY = 0;
  private viewport = 0;
  /** The list the viewport was measured with. */
  private laidOutSerial = -1;
  /** The list and the highlight the scroll was last moved for. */
  private shownSerial = -1;
  private shownHighlight = -1;
  private readonly tapHandlers: Array<() => void> = [];

  /**
   * Keyboard focus that Tab has taken into the list is on a row, and Enter then presses that
   * row. The arrows cannot take the focus along, so they do not move the highlight away from it.
   */
  private readonly rowKeys = new GlassFocusKeys(press => listMoveOf(press) !== undefined);

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };

  private onDismiss = (): void => this.lists.store?.dismiss();

  private onScroll = (event: { y: number }): void => {
    this.scrollActivity.onScroll();
    this.scrollY = event.y;
  };

  private onScrollEnd = (event: { y: number }): void => {
    this.scrollActivity.onScrollEnd();
    this.scrollY = event.y;
  };

  /** The rows are laid out: the list opens on its highlighted row. */
  private onListLayout = (frame: ElementFrame): void => {
    this.viewport = frame.height;
    this.laidOutSerial = this.lists.read()?.serial ?? -1;
    this.showHighlighted();
  };

  private tapHandler(index: number): () => void {
    let handler = this.tapHandlers[index];
    if (handler === undefined) {
      handler = () => this.lists.store?.choose(index);
      this.tapHandlers[index] = handler;
    }
    return handler;
  }

  /** Scrolls the highlighted row into view, when the highlight has moved or the list is new. */
  private showHighlighted(): void {
    const list = this.lists.read();
    if (this.isDestroyed() || list === undefined || !list.open || list.serial !== this.laidOutSerial) {
      return;
    }
    if (list.serial !== this.shownSerial) {
      this.shownSerial = list.serial;
      this.shownHighlight = -1;
      this.scrollY = 0;
    }
    if (list.highlighted < 0 || list.highlighted === this.shownHighlight) {
      return;
    }
    this.shownHighlight = list.highlighted;
    const offset = scrollShowing(this.scrollY, this.viewport, list.highlighted * ROW_STEP, height.menuRow);
    if (offset !== this.scrollY) {
      this.scrollY = offset;
      scrollListTo(this.scroll, offset);
    }
  }

  onRender(): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const list = this.lists.read();
    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={false} onLayout={this.onLayout} />;
    <GlassOverlay open={list !== undefined && list.open} onDismiss={this.onDismiss} placement="free" anchored={true}>
      {list !== undefined && this.state.width > 0 ? this.renderList(list, theme) : undefined}
    </GlassOverlay>;
    // Once the rows of this render are in place.
    this.renderer.onRenderComplete(() => this.showHighlighted());
  }

  private renderList(list: GlassSelectPresentation, theme: GlassTheme): void {
    const { top, bottom, side, glassMaterial } = this.viewModel;
    const bounds: GlassAnchorBounds = {
      width: this.state.width,
      height: this.state.height,
      top: top ?? 0,
      bottom: bottom ?? 0,
      side: side ?? spacing.gap * 2,
    };
    const { options, anchor, value, highlighted, serial } = list;
    const count = options.length;
    const rows = count * ROW_STEP - spacing.rowGap;
    const shown = Math.min(rows, MAX_ROWS_SHOWN * ROW_STEP);
    const listHeight = selectListHeight(shown + spacing.menuPadding * 2, anchor, bounds, ANCHOR_GAP);
    const width = Math.min(Math.max(anchor.width, MIN_WIDTH), bounds.width - bounds.side * 2);
    const place = hangFrom(anchor, width, listHeight, bounds, ANCHOR_GAP);
    <LiquidGlass
      {...GlassMaterials.sheet}
      // Another surface for each list, so that one does not travel from where the last one hung.
      key={`list${serial}`}
      position="absolute"
      left={place.left}
      top={place.top}
      width={width}
      height={listHeight}
      borderRadius={radius.panel}
      glassTint={theme.panelTint}
      glassMaterial={glassMaterial}
      paddingLeft={spacing.menuPadding}
      paddingRight={spacing.menuPadding}
      paddingTop={spacing.menuPadding}
      paddingBottom={spacing.menuPadding}
      flexDirection="column"
    >
      <scroll
        ref={this.scroll}
        width="100%"
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        bounces={false}
        showsVerticalScrollIndicator={rows > listHeight - spacing.menuPadding * 2}
        onLayout={this.onListLayout}
        onDragStart={this.scrollActivity.onDragStart}
        onScroll={this.onScroll}
        onScrollEnd={this.onScrollEnd}
      >
        {options.forEach((option, index) => {
          const last = index === count - 1;
          <GlassMenuRow
            key={option.id}
            title={option.title}
            icon={option.icon}
            enabled={option.enabled}
            selected={option.id === value}
            highlighted={index === highlighted}
            divided={!last}
            marginBottom={last ? 0 : spacing.rowGap}
            elementRef={this.rowKeys}
            theme={this.viewModel.theme}
            onTap={this.tapHandler(index)}
          />;
        })}
      </scroll>
    </LiquidGlass>;
  }
}
