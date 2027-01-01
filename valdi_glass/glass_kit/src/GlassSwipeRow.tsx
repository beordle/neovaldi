import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassAction } from './GlassAction';
import { animateChange } from './GlassAnimatedChange';
import { DragGesture, DragRelease, DragSample } from './GlassDrag';
import { GlassIcon } from './GlassIcon';
import { GLASS_METRICS, concentricRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPressable } from './GlassPressable';
import { glassRoleColors } from './GlassRole';
import { GlassSwipeReach, GlassSwipeSide, swipeActionsFrame, swipeCommit, swipeFollow, swipeOffsetOf, swipeRest } from './GlassSwipe';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { radius, spacing, type } = GLASS_METRICS;
const ACTION_WIDTH = GLASS_METRICS.space(15);
const ACTION_GAP = spacing.gap;
/** What an action keeps to the edges of the row, and its corners, which follow those of a card around the row. */
const ACTION_INSET = spacing.rowGap;
const ACTION_RADIUS = concentricRadius(radius.card, ACTION_INSET);
const ICON_SIZE = 20;
const ICON_GAP = spacing.rowGap / 2;
/** The least height of a row whose actions show their title under their icon. */
const TITLED_HEIGHT = ICON_SIZE + ICON_GAP + type.captionStrong.height + (ACTION_INSET + spacing.rowGap) * 2;
const NO_ACTIONS: readonly GlassAction[] = [];

/** The room `count` actions take. The content has a margin of its own, so there is no gap on its side. */
function reachOf(count: number): number {
  return count === 0 ? 0 : ACTION_INSET + count * ACTION_WIDTH + (count - 1) * ACTION_GAP;
}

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
  height: number;
  /** The side whose outermost action runs if the finger lifts now. */
  committing?: GlassSwipeSide;
}

/** The row that is open. Only one is at a time, on whichever page: another one opening closes it. */
let openRow: GlassSwipeRow | undefined;

/**
 * A row whose content moves aside under a finger to uncover actions beside it. The content is the
 * row's children, as wide as the parent, and gives the row its height; the actions are rounded
 * buttons that grow out of the edge into the room it leaves, so a row without a fill of its own
 * can sit flat on a card, as a `GlassListRow` does. In a low row they show their icon alone. A tap on the open content closes the row, as does the choice of an action
 * and another row opening.
 *
 * A swipe is not to be the only way to an action: a screen reader and a keyboard reach the
 * actions only while they show, so the owner gives another way, such as `revealed` or a menu.
 */
export class GlassSwipeRow extends StatefulComponent<GlassSwipeRowViewModel, GlassSwipeRowState> {
  state: GlassSwipeRowState = { offset: 0, width: 0, height: 0 };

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
      leading: reachOf(this.leading.length),
      trailing: reachOf(this.trailing.length),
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
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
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
    // Both sides are there at no size while closed: an element that comes as the row opens
    // would be at its full size at once, where the content is still on its way.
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
    const { committing, height } = this.state;
    const trailing = side === 'trailing';
    const { width, scale } = swipeActionsFrame(room, this.reach[side]);
    // Scaled about its middle, and moved so that the edge it grows out of stays where it is.
    const shift = (width * (1 - scale)) / 2;
    const titled = height === 0 || height >= TITLED_HEIGHT;
    // The one nearest the edge is first in the list and, on the trailing side, last in the row.
    const order = actions.map((_, index) => (trailing ? actions.length - 1 - index : index));
    <view
      key={side}
      position="absolute"
      top={0}
      left={trailing ? undefined : 0}
      right={trailing ? 0 : undefined}
      width={width}
      height="100%"
      paddingTop={ACTION_INSET}
      paddingBottom={ACTION_INSET}
      paddingLeft={trailing ? 0 : ACTION_INSET}
      paddingRight={trailing ? ACTION_INSET : 0}
      flexDirection="row"
      scaleX={scale}
      scaleY={scale}
      translationX={trailing ? shift : -shift}
      opacity={scale}
      touchEnabled={room > 0}
      accessibilityNavigation={room > 0 ? undefined : 'ignored'}
    >
      {order.forEach((index, place) => {
        const action = actions[index];
        const colors = glassRoleColors(theme, action.role);
        const { icon, title } = action;
        // The outermost action takes the room of the others while letting go would run it.
        const yields = committing === side && index > 0;
        <GlassPressable
          key={`action${index}`}
          height="100%"
          flexGrow={yields ? 0 : 1}
          flexShrink={1}
          flexBasis={0}
          marginLeft={place > 0 && committing !== side ? ACTION_GAP : 0}
          opacity={yields ? 0 : 1}
          borderRadius={ACTION_RADIUS}
          slowClipping={true}
          backgroundColor={colors.fill}
          hoverFill={colors.fillHover}
          justifyContent="center"
          alignItems="center"
          enabled={action.enabled}
          accessibilityLabel={title}
          onTap={() => this.choose(action)}
        >
          <layout width={ACTION_WIDTH} flexShrink={0} flexDirection="column" alignItems="center">
            {icon !== undefined ? <GlassIcon name={icon} size={ICON_SIZE} color={colors.onFill} /> : undefined}
            {titled || icon === undefined ? (
              <label
                {...type.captionStrong}
                value={title}
                color={colors.onFill}
                numberOfLines={1}
                textAlign="center"
                width={ACTION_WIDTH - spacing.gap}
                marginTop={icon === undefined ? 0 : ICON_GAP}
              />
            ) : undefined}
          </layout>
        </GlassPressable>;
      })}
    </view>;
  }
}
