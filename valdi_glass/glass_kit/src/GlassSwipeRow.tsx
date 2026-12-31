import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassAction } from './GlassAction';
import { animateChange } from './GlassAnimatedChange';
import { DragGesture, DragRelease, DragSample } from './GlassDrag';
import { GlassIcon } from './GlassIcon';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPressable } from './GlassPressable';
import { glassRoleColors } from './GlassRole';
import { GlassSwipeReach, GlassSwipeSide, swipeCommit, swipeFollow, swipeOffsetOf, swipeRest } from './GlassSwipe';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { spacing, type } = GLASS_METRICS;
const ACTION_WIDTH = GLASS_METRICS.space(18);
const ICON_SIZE = 20;
const NO_ACTIONS: readonly GlassAction[] = [];

export interface GlassSwipeRowViewModel {
  /** The actions the row uncovers when swiped away from its leading edge, the one nearest the edge first. */
  leading?: readonly GlassAction[];
  /** The actions the row uncovers when swiped away from its trailing edge, the one nearest the edge first. */
  trailing?: readonly GlassAction[];
  /**
   * Whether a swipe across most of the row runs the action nearest the edge without another tap.
   * Leave it out where that action cannot be taken back. Defaults to false.
   */
  fullSwipe?: boolean;
  /**
   * The side that shows its actions, for an owner that shows them by other means too, as a button
   * for those who do not swipe. A change to it opens or closes the row; what the person does is
   * told through `onReveal`.
   */
  revealed?: GlassSwipeSide;
  /** Called with the side that comes to show its actions, or with undefined as the row closes. */
  onReveal?: (side: GlassSwipeSide | undefined) => void;
  /**
   * What a screen reader calls the content while the row is open: it is one button then, which
   * closes the row, and what is in it is out of reach.
   */
  closeLabel: string;
  /** False leaves the row where it is, closed. Its content is the owner's to take out of use. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  children?: unknown;
}

interface GlassSwipeRowState {
  /** How far the content is from its place. */
  offset: number;
  width: number;
  /** The side whose outermost action runs if the finger lifts now. */
  committing?: GlassSwipeSide;
}

/** The row that is open. Only one is at a time, on whichever page: another one opening closes it. */
let openRow: GlassSwipeRow | undefined;

/**
 * A row whose content moves aside under a finger to uncover actions beside it. The content is the
 * row's children, as wide as the parent, and gives the row its height; the actions take exactly
 * the room it leaves, so a row without a fill of its own can sit flat on a card, as a
 * `GlassListRow` does. A tap on the open content closes the row, as does the choice of an action
 * and another row opening.
 *
 * A swipe is not to be the only way to an action: a screen reader and a keyboard reach the
 * actions only while they show, so the owner gives another way, such as `revealed` or a menu.
 */
export class GlassSwipeRow extends StatefulComponent<GlassSwipeRowViewModel, GlassSwipeRowState> {
  state: GlassSwipeRowState = { offset: 0, width: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  /** The side the row rests showing; the content may be elsewhere, under a finger. */
  private side?: GlassSwipeSide;
  private base = 0;

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    enabled: () => this.viewModel.enabled !== false && (this.reach.leading > 0 || this.reach.trailing > 0),
    onBegin: () => {
      this.base = this.state.offset;
      this.takeOpen();
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  private get leading(): readonly GlassAction[] {
    return this.viewModel.leading ?? NO_ACTIONS;
  }

  private get trailing(): readonly GlassAction[] {
    return this.viewModel.trailing ?? NO_ACTIONS;
  }

  private get reach(): GlassSwipeReach {
    const { fullSwipe } = this.viewModel;
    const usable = (actions: readonly GlassAction[]): boolean => fullSwipe === true && actions.length > 0 && actions[0].enabled !== false;
    return {
      leading: this.leading.length * ACTION_WIDTH,
      trailing: this.trailing.length * ACTION_WIDTH,
      width: this.state.width,
      fullLeading: usable(this.leading),
      fullTrailing: usable(this.trailing),
    };
  }

  onCreate(): void {
    this.registerDisposable(() => {
      if (openRow === this) {
        openRow = undefined;
      }
    });
  }

  onViewModelUpdate(previous?: Readonly<GlassSwipeRowViewModel>): void {
    const { revealed, enabled } = this.viewModel;
    const asked = previous === undefined ? revealed !== undefined : previous.revealed !== revealed;
    const target = enabled === false ? undefined : asked ? revealed : this.side;
    if (target !== this.side) {
      if (target !== undefined) {
        this.takeOpen();
      }
      this.side = target;
      this.moveToRest();
    } else if (previous !== undefined && !this.drag.dragging && this.state.offset !== swipeOffsetOf(this.side, this.reach)) {
      // An open row was given other actions, or none.
      if (this.side !== undefined && this.reach[this.side] === 0) {
        this.side = undefined;
      }
      this.moveToRest();
    }
  }

  private moveToRest(): void {
    animateChange(this, GlassMotion.settle, () => {
      this.setState({ offset: swipeOffsetOf(this.side, this.reach), committing: undefined });
    });
  }

  /** Makes this the row that is open, and closes the one that was. */
  private takeOpen(): void {
    if (openRow !== this) {
      const other = openRow;
      openRow = this;
      other?.close();
    }
  }

  /** Runs inside an animation. */
  private rest(side: GlassSwipeSide | undefined): void {
    const changed = side !== this.side;
    this.side = side;
    if (side === undefined && openRow === this) {
      openRow = undefined;
    }
    this.setState({ offset: swipeOffsetOf(side, this.reach), committing: undefined });
    if (changed) {
      this.viewModel.onReveal?.(side);
    }
  }

  private close = (): void => {
    if (!this.isDestroyed()) {
      this.animate(GlassMotion.settle, () => this.rest(undefined));
    }
  };

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  private onDragMove(sample: DragSample): void {
    const { reach } = this;
    const offset = swipeFollow(this.base + sample.deltaX, reach);
    const committing = swipeCommit(offset, reach);
    if (committing !== this.state.committing) {
      // The outermost action takes the others' room, or gives it back, at a spring.
      this.animate(GlassMotion.select, () => this.setState({ offset, committing }));
    } else {
      this.setState({ offset });
    }
  }

  private onDragEnd(release: DragRelease): void {
    const { offset, committing } = this.state;
    if (committing !== undefined) {
      const action = (committing === 'leading' ? this.leading : this.trailing)[0];
      this.rest(undefined);
      action.onTap();
      return;
    }
    this.rest(swipeRest(offset, release.flickX, this.reach));
  }

  private choose(action: GlassAction): void {
    this.close();
    action.onTap();
  }

  onRender(): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { offset } = this.state;
    // Both sides are there at no width while closed: an element that comes as the row opens
    // would be at its full width at once, where the content is still on its way.
    <view width="100%" slowClipping={true} onLayout={this.onLayout}>
      {this.leading.length > 0 ? this.renderActions('leading', this.leading, Math.max(0, offset), theme) : undefined}
      {this.trailing.length > 0 ? this.renderActions('trailing', this.trailing, Math.max(0, -offset), theme) : undefined}
      <view key="content" width="100%" translationX={offset} {...this.drag.handlers}>
        <slot />
        {offset !== 0 && this.side !== undefined ? (
          // Over the content, so that a tap on it closes the row and does nothing else.
          <view
            key="cover"
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            accessibilityCategory="button"
            accessibilityLabel={this.viewModel.closeLabel}
            onTap={this.close}
          />
        ) : undefined}
      </view>
    </view>;
  }

  private renderActions(side: GlassSwipeSide, actions: readonly GlassAction[], room: number, theme: GlassTheme): void {
    const { committing } = this.state;
    // The one nearest the edge is first in the list and, on the trailing side, last in the row.
    const order = actions.map((_, index) => (side === 'leading' ? index : actions.length - 1 - index));
    <view
      key={side}
      position="absolute"
      top={0}
      left={side === 'leading' ? 0 : undefined}
      right={side === 'trailing' ? 0 : undefined}
      width={room}
      accessibilityNavigation={room > 0 ? undefined : 'ignored'}
      height="100%"
      flexDirection="row"
    >
      {order.forEach(index => {
        const action = actions[index];
        const colors = glassRoleColors(theme, action.role);
        <GlassPressable
          key={`action${index}`}
          height="100%"
          flexGrow={committing === side && index > 0 ? 0 : 1}
          flexShrink={1}
          flexBasis={0}
          slowClipping={true}
          backgroundColor={colors.fill}
          hoverFill={colors.fillHover}
          justifyContent="center"
          alignItems="center"
          enabled={action.enabled}
          accessibilityLabel={action.title}
          onTap={() => this.choose(action)}
        >
          <layout width={ACTION_WIDTH} flexShrink={0} flexDirection="column" alignItems="center">
            {action.icon !== undefined ? (
              <GlassIcon name={action.icon} size={ICON_SIZE} color={colors.onFill} marginBottom={spacing.rowGap / 2} />
            ) : undefined}
            <label {...type.labelStrong} value={action.title} color={colors.onFill} numberOfLines={1} textAlign="center" width={ACTION_WIDTH - spacing.gap} />
          </layout>
        </GlassPressable>;
      })}
    </view>;
  }
}
