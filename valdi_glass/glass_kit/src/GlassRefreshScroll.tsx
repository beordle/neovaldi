import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ScrollEvent, ScrollDragEndingEvent } from 'valdi_tsx/src/GestureEvents';
import { animateChange } from './GlassAnimatedChange';
import { GlassIcon } from './GlassIcon';
import { GlassScrollActivity } from './GlassInteraction';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { pullOf, refreshProgress, startsRefresh } from './GlassRefresh';
import { GlassSpinner } from './GlassSpinner';
import { GlassStore } from './GlassStore';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** The room the spinner has over the content during a refresh. */
const INDICATOR_HEIGHT = GLASS_METRICS.height.bar;
const MARK_SIZE = 22;

export interface GlassRefreshScrollViewModel {
  /** Whether a refresh is under way: the content then stands lower, under a spinner. */
  refreshing: boolean;
  /**
   * The person pulled the content down far enough and let go. The owner sets `refreshing` for as
   * long as the work takes; an owner that does not lets the content spring back.
   */
  onRefresh: () => void;
  /** What a screen reader says is under way while it refreshes. */
  refreshingLabel: string;
  /** False leaves a plain scroll. Defaults to true. */
  enabled?: boolean;
  /** Called as the content scrolls, with how far; below 0 while it is pulled past its top. */
  onScroll?: (offset: number) => void;
  /** Defaults to `'100%'`. */
  width?: number | string;
  /** Left out, the scroll takes the room its parent has left. */
  height?: number | string;
  /** Around the content, which scrolls through it: room for bars that float over the scroll. */
  paddingTop?: number;
  paddingBottom?: number;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  children?: unknown;
}

interface GlassRefreshScrollState {
  /** Whether the content makes room for the spinner. Follows `refreshing`, at a spring. */
  held: boolean;
}

/**
 * A vertical scroll whose content is pulled down past its top to refresh it. An arrow comes in
 * over the content with the pull and turns over once letting go refreshes; during the refresh a
 * spinner stands in its place.
 *
 * It is a gesture of touch: a mouse wheel and the keyboard stop at the top. An app that runs
 * with either gives another way to refresh as well, such as a button.
 */
export class GlassRefreshScroll extends StatefulComponent<GlassRefreshScrollViewModel, GlassRefreshScrollState> {
  state: GlassRefreshScrollState = { held: false };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly activity = new GlassScrollActivity(this);
  /** Outside the state, so that a pull renders the mark again and not the content. */
  private readonly pull = new GlassStore(0);

  onCreate(): void {
    this.state = { held: this.viewModel.refreshing };
  }

  onViewModelUpdate(previous?: Readonly<GlassRefreshScrollViewModel>): void {
    const { refreshing } = this.viewModel;
    if (previous !== undefined && previous.refreshing !== refreshing) {
      animateChange(this, GlassMotion.settle, () => this.setState({ held: refreshing }));
    }
  }

  private onScroll = (event: ScrollEvent): void => {
    this.activity.onScroll();
    this.moved(event.y);
  };

  private onScrollEnd = (event: ScrollEvent): void => {
    this.activity.onScrollEnd();
    this.moved(event.y);
  };

  private moved(offset: number): void {
    this.pull.set(pullOf(offset));
    this.viewModel.onScroll?.(offset);
  }

  private onDragEnding = (event: ScrollDragEndingEvent): undefined => {
    const { enabled, refreshing, onRefresh } = this.viewModel;
    if (enabled !== false && startsRefresh(event.y, refreshing)) {
      onRefresh();
    }
    return undefined;
  };

  onRender(): void {
    const { enabled, refreshing, refreshingLabel, width, height, paddingTop, paddingBottom } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const pullable = enabled !== false;
    <scroll
      width={width ?? '100%'}
      height={height}
      flexGrow={height === undefined ? 1 : 0}
      flexShrink={1}
      flexBasis={height === undefined ? 0 : undefined}
      paddingTop={paddingTop}
      paddingBottom={paddingBottom}
      bouncesFromDragAtStart={pullable}
      bouncesVerticalWithSmallContent={pullable}
      onDragStart={this.activity.onDragStart}
      onScroll={this.onScroll}
      onDragEnding={this.onDragEnding}
      onScrollEnd={this.onScrollEnd}
    >
      {/* At no height it holds the mark over the top of the content, where a pull uncovers it. */}
      <layout key="indicator" width="100%" height={this.state.held ? INDICATOR_HEIGHT : 0}>
        {pullable || refreshing ? (
          <GlassRefreshMark pull={this.pull} refreshing={refreshing} label={refreshingLabel} theme={theme} />
        ) : undefined}
      </layout>
      <slot />
    </scroll>;
  }
}

interface GlassRefreshMarkViewModel {
  pull: GlassStore<number>;
  refreshing: boolean;
  label: string;
  theme: GlassTheme;
}

/** The arrow of a pull and the spinner of a refresh. */
class GlassRefreshMark extends Component<GlassRefreshMarkViewModel> {
  onCreate(): void {
    this.registerDisposable(this.viewModel.pull.subscribe(() => this.scheduleRender()));
  }

  onRender(): void {
    const { pull, refreshing, label, theme } = this.viewModel;
    const progress = refreshProgress(pull.current);
    <view
      position="absolute"
      left={0}
      bottom={0}
      width="100%"
      height={INDICATOR_HEIGHT}
      // Over the top of the content, where the scroll takes nothing to be in sight.
      limitToViewport={false}
      justifyContent="center"
      alignItems="center"
      touchEnabled={false}
      accessibilityLabel={refreshing ? label : undefined}
      accessibilityNavigation={refreshing ? 'leaf' : 'ignored'}
    >
      {refreshing ? (
        <GlassSpinner key="spinner" size={MARK_SIZE} color={theme.secondaryText} />
      ) : (
        // Turns over in the second half of the pull, so that it points up when letting go refreshes.
        <GlassIcon
          key="arrow"
          name="arrowDown"
          size={MARK_SIZE}
          color={theme.secondaryText}
          opacity={progress}
          rotation={Math.PI * Math.max(0, progress * 2 - 1)}
        />
      )}
    </view>;
  }
}
