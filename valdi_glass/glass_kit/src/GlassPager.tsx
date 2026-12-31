import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ContentSizeChangeEvent, ScrollEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassScrolledEdges } from './GlassEdgeFade';
import { GlassEdgeFadeScrim } from './GlassEdgeFadeScrim';
import { GlassScrollActivity } from './GlassInteraction';
import {
  GlassPagePrebuild,
  GlassPagePresence,
  PAGE_PREBUILD_INTERVAL_MS,
  nextPageToBuild,
  pagesBuiltWith,
} from './GlassPages';
import { GlassPresenceProvider } from './GlassStore';

export interface GlassPagerViewModel {
  /**
   * The pages' names, in the order they sit side by side. Each names the slot its content is
   * given in: `<slotted slot="name">...</slotted>`. Hand over the same array every time.
   */
  pages: readonly string[];
  /** The page showing. Changing it shows another page at once; the app animates what it wants around that. */
  activePage: string;
  /**
   * Whether the pages nobody has been to are built ahead of their first visit, one per
   * `prebuildIntervalMs` from when the pager is created. Without it a page is built when it is
   * first shown. Defaults to true.
   */
  prebuild?: boolean;
  /** How long the pager waits before each page it builds ahead, in milliseconds. Defaults to 400. */
  prebuildIntervalMs?: number;
  /**
   * The pages to build ahead, in the order to build them. A page left out is built when it is
   * first shown. Defaults to `pages`. Hand over the same array every time.
   */
  prebuildOrder?: readonly string[];
  /** Space kept inside every page's scroll, around its content. */
  paddingTop?: number;
  paddingRight?: number;
  paddingBottom?: number;
  paddingLeft?: number;
  /**
   * How much of the pager's bottom a bar floats over, such as a tab bar. What scrolls under it is
   * blurred, by a `GlassEdgeFadeScrim` that is there while something does. Without it there is none.
   */
  bottomBarHeight?: number;
  /** How far that blur goes on beyond the pager on either side, where the bar's page is wider. */
  bottomBarOutset?: number;
  /** Called with how far `page` is scrolled, in points, as that changes. */
  onScroll?: (page: string, y: number) => void;
  children?: unknown;
}

interface PageScrollHandlers {
  activity: GlassScrollActivity;
  onScroll: (event: ScrollEvent) => void;
  onScrollEnd: (event: ScrollEvent) => void;
  edges: GlassScrolledEdges;
  onLayout: (frame: ElementFrame) => void;
  onContentSizeChange: (size: ContentSizeChangeEvent) => void;
}

interface GlassPagerState {
  /** The pages that are built. A page is kept from when it is built. */
  built: readonly string[];
  /** Something of the page showing is under the bar at the bottom. */
  underBar: boolean;
}

/**
 * Pages kept alive side by side, of which one shows: a tab bar's pages.
 *
 * Each page is a vertical scroll the size of the element the pager is in, and that element is
 * the viewport: the active page fills it and the others sit beside it, outside it, where they
 * have no views and draw nothing. Changing `activePage` therefore builds and destroys nothing.
 * The pager emits the pages only, so the element around it must have a size of its own.
 *
 * - A page is built once, when it is first shown or when its turn to be built ahead comes, and
 *   is kept until the pager is destroyed: its content keeps its state.
 * - A page that is away is no part of the accessibility tree: nothing in it is there to reach, and
 *   nothing walks it.
 * - A page keeps its scroll position while it is away, since its scroll is never destroyed.
 * - A page that is away is not rendered again when a store changes: the pager provides a
 *   `GlassPresenceStore` around each page, and the store readers inside render once when the
 *   page is back. What the app passes to a page's content still reaches it at once.
 * - A page is not built ahead while a finger is down or a scroll is moving: its turn waits
 *   until the person is doing nothing (`GlassInteraction`).
 *
 * The content of a page is a named slot, so the app re-renders it without the pager:
 *
 *     <GlassPager pages={PAGES} activePage={PAGES[tab]}>
 *       <slotted slot="inbox"><Inbox /></slotted>
 *       <slotted slot="settings"><Settings /></slotted>
 *     </GlassPager>
 */
export class GlassPager extends StatefulComponent<GlassPagerViewModel, GlassPagerState> {
  state: GlassPagerState = { built: [], underBar: false };

  private presence!: GlassPagePresence;

  private readonly prebuild = new GlassPagePrebuild({
    owner: this,
    next: () => nextPageToBuild(this.viewModel.pages, this.state.built, this.viewModel.prebuildOrder),
    build: page => this.setState({ built: pagesBuiltWith(this.state.built, page) }),
    intervalMs: () =>
      this.viewModel.prebuild === false ? undefined : this.viewModel.prebuildIntervalMs ?? PAGE_PREBUILD_INTERVAL_MS,
  });

  private readonly scrollHandlers: { [page: string]: PageScrollHandlers | undefined } = {};

  onCreate(): void {
    const { activePage } = this.viewModel;
    this.presence = new GlassPagePresence(activePage);
    this.state = { built: [activePage], underBar: false };
  }

  onViewModelUpdate(): void {
    const { activePage } = this.viewModel;
    if (activePage !== this.presence.current) {
      this.presence.show(activePage);
      // The page is built with the change that shows it, if it was not built ahead.
      this.setState({ built: pagesBuiltWith(this.state.built, activePage), underBar: this.scrollHandlersOf(activePage).edges.bottom });
    }
    this.prebuild.schedule();
  }

  /** The handlers of `page`'s scroll, the same functions for as long as the pager is there. */
  private scrollHandlersOf(page: string): PageScrollHandlers {
    let handlers = this.scrollHandlers[page];
    if (handlers === undefined) {
      // The scroll says when it is dragged, moves and settles, so that building waits for it.
      const activity = new GlassScrollActivity(this);
      const edges = new GlassScrolledEdges(() => {
        if (page === this.viewModel.activePage && edges.bottom !== this.state.underBar) {
          this.setState({ underBar: edges.bottom });
        }
      });
      handlers = {
        activity,
        edges,
        onLayout: ({ height }) => edges.sized({ viewport: height }),
        onContentSizeChange: ({ height }) => edges.sized({ content: height }),
        onScroll: event => {
          activity.onScroll();
          edges.moved(event.y);
          this.viewModel.onScroll?.(page, event.y);
        },
        onScrollEnd: event => {
          activity.onScrollEnd();
          edges.moved(event.y);
          this.viewModel.onScroll?.(page, event.y);
        },
      };
      this.scrollHandlers[page] = handlers;
    }
    return handlers;
  }

  onRender(): void {
    const { pages, activePage, bottomBarHeight, bottomBarOutset } = this.viewModel;
    const { built, underBar } = this.state;
    const activeIndex = pages.indexOf(activePage);
    pages.forEach((page, index) => {
      if (built.indexOf(page) >= 0) {
        this.renderPage(page, index - activeIndex);
      }
    });
    if (underBar && bottomBarHeight !== undefined) {
      <GlassEdgeFadeScrim key="under bar" edge="bottom" height={bottomBarHeight} outset={bottomBarOutset} />;
    }
  }

  /**
   * One page, `offset` pages after the one showing. `left` is measured from the edge the layout
   * starts at, so the page showing fills the viewport in either direction of writing, and the
   * pages after it sit to its right in a left-to-right layout and to its left in a right-to-left one.
   */
  private renderPage(page: string, offset: number): void {
    const vm = this.viewModel;
    const handlers = this.scrollHandlersOf(page);
    <GlassPresenceProvider key={page} value={this.presence.of(page)}>
      <scroll
        position="absolute"
        top={0}
        left={`${offset * 100}%`}
        width="100%"
        height="100%"
        paddingTop={vm.paddingTop}
        paddingRight={vm.paddingRight}
        paddingBottom={vm.paddingBottom}
        paddingLeft={vm.paddingLeft}
        showsVerticalScrollIndicator={false}
        bounces={true}
        cancelsTouchesOnScroll={true}
        accessibilityNavigation={offset === 0 ? undefined : 'ignored'}
        onDragStart={handlers.activity.onDragStart}
        onScroll={vm.onScroll === undefined && vm.bottomBarHeight === undefined ? undefined : handlers.onScroll}
        onScrollEnd={handlers.onScrollEnd}
        onLayout={vm.bottomBarHeight === undefined ? undefined : handlers.onLayout}
        onContentSizeChange={vm.bottomBarHeight === undefined ? undefined : handlers.onContentSizeChange}
      >
        <slot name={page} />
      </scroll>
    </GlassPresenceProvider>;
  }
}
