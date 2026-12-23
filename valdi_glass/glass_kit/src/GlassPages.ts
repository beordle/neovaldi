import { GlassPresenceStore } from './GlassStore';

/**
 * How long a pager waits before it builds the next page nobody has been to: long enough for
 * what the person is doing to be answered and drawn in between.
 */
export const PAGE_PREBUILD_INTERVAL_MS = 400;

/** `built` with `page` built as well: the same array if it already is. */
export function pagesBuiltWith(built: readonly string[], page: string): readonly string[] {
  return built.indexOf(page) >= 0 ? built : [...built, page];
}

/**
 * The page to build next: the first of `order` that is one of `pages` and is not built, or
 * undefined when none is left. `order` is `pages` unless given, and a page it leaves out is
 * built only when it is shown.
 */
export function nextPageToBuild(
  pages: readonly string[],
  built: readonly string[],
  order: readonly string[] = pages,
): string | undefined {
  return order.find(page => built.indexOf(page) < 0 && pages.indexOf(page) >= 0);
}

/**
 * Which of a set of pages kept alive together is the one showing. Each page has a presence
 * store, true for the page showing and false for the others, which the pager provides around
 * the page: a store reader inside a page that is away does not render its control again when a
 * store changes, and does so once when the page is back.
 */
export class GlassPagePresence {
  private readonly stores: { [page: string]: GlassPresenceStore | undefined } = {};

  constructor(private active: string) {}

  /** The page showing. */
  get current(): string {
    return this.active;
  }

  /** The presence of `page`: the same store for as long as the pages are kept. */
  of(page: string): GlassPresenceStore {
    let store = this.stores[page];
    if (store === undefined) {
      store = new GlassPresenceStore(page === this.active);
      this.stores[page] = store;
    }
    return store;
  }

  /** Makes `page` the one showing: the page that was leaves first, then `page` is back. */
  show(page: string): void {
    if (page === this.active) {
      return;
    }
    this.stores[this.active]?.set(false);
    this.active = page;
    this.stores[page]?.set(true);
  }
}

/** The timers a pre-build runs on. The default is the runtime's own. */
export interface GlassPageTimers {
  set(callback: () => void, delayMs: number): number;
  clear(timer: number): void;
}

const RUNTIME_TIMERS: GlassPageTimers = {
  set: (callback, delayMs) => setTimeout(callback, delayMs),
  clear: timer => clearTimeout(timer),
};

export interface GlassPagePrebuildConfig {
  /** The page to build next, or undefined when none is left. Asked when a wait starts and when it ends. */
  next: () => string | undefined;
  /** Builds `page`. */
  build: (page: string) => void;
  /** How long to wait before each page, in milliseconds; undefined while pages are not to be built ahead. */
  intervalMs: () => number | undefined;
  timers?: GlassPageTimers;
}

/**
 * Builds the pages nobody has been to, one per wait, so that a first visit shows a page as
 * quickly as a later one. One timer at most is pending, and none once the last page is built:
 * nothing is left running.
 */
export class GlassPagePrebuild {
  private timer?: number;
  private readonly timers: GlassPageTimers;

  constructor(private readonly config: GlassPagePrebuildConfig) {
    this.timers = config.timers ?? RUNTIME_TIMERS;
  }

  /** Whether a wait is pending. */
  get waiting(): boolean {
    return this.timer !== undefined;
  }

  /**
   * Starts the wait for the next page, unless one is pending, none is left or pages are not to
   * be built ahead; in that last case a pending wait is dropped. Called again when any of those
   * may have changed.
   */
  schedule(): void {
    const intervalMs = this.config.intervalMs();
    if (intervalMs === undefined) {
      this.stop();
      return;
    }
    if (this.timer === undefined && this.config.next() !== undefined) {
      this.timer = this.timers.set(this.onTurn, intervalMs);
    }
  }

  /** Drops the pending wait. */
  stop(): void {
    if (this.timer !== undefined) {
      this.timers.clear(this.timer);
      this.timer = undefined;
    }
  }

  private onTurn = (): void => {
    this.timer = undefined;
    // A page shown in the meantime is built already, so the turn goes to the one after it.
    const page = this.config.next();
    if (page === undefined) {
      return;
    }
    this.config.build(page);
    this.schedule();
  };
}
