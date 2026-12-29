import { StatefulComponent } from 'valdi_core/src/Component';
import { TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { DragGesture } from './GlassDrag';
import { clamp } from './GlassGeometry';
import { GlassTask } from './GlassLifetime';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import {
  GlassFluidShellPalette,
  GlassFluidShellRect,
  GlassFluidShellTokens,
  computeFluidShellGridLayout,
  fluidShellCellRect,
  fluidShellIndexAt,
  fluidShellPaletteFor,
  fluidShellRectAround,
  fluidShellTailRect,
  fluidShellTokens,
} from './GlassFluidShellTokens';

/** Render-prop context passed to each card inside `GlassFluidShellWall`. */
export interface GlassFluidShellItemContext {
  readonly index: number;
  readonly focused: boolean;
  readonly width: number;
  readonly height: number;
  readonly radius: number;
  readonly palette: GlassFluidShellPalette;
}

export interface GlassFluidShellWallViewModel {
  /** Number of items rendered on the wall. */
  readonly count: number;
  /** Stable keys per item (also used as deterministic palette seeds). */
  readonly itemKeys?: readonly string[];
  /** Appearance mode; resolves light or dark fluid-shell tokens. */
  readonly dark?: boolean;
  /** Optional token overrides merged onto the theme preset. */
  readonly tokens?: Partial<GlassFluidShellTokens>;
  /** Override column count (defaults to responsive 3 compact / 4 wide). */
  readonly columns?: number;
  /** Optional explicit width in points; when omitted, measured automatically via `onLayout`. */
  readonly width?: number;
  /** Initial focused card index on first mount (default 0). */
  readonly initialFocusedIndex?: number;
  /** Optional controlled focused card index. */
  readonly focusedIndex?: number;
  /** Merge group id shared by the leading shell and trailing tail piece (default 41). */
  readonly mergeGroup?: number;
  /**
   * When true, dragging a finger across the wall continuously flows the fluid shell
   * to the card under the finger. Disable when nested inside a vertical scroll view
   * with many rows so vertical scrolling takes priority while taps still flow the shell.
   */
  readonly scrubEnabled?: boolean;
  /**
   * `'second-tap'` (default): tapping an unfocused card flows the fluid shell onto it;
   * tapping the already-focused card invokes `onActivateItem`.
   * `'immediate'`: tapping any card flows the shell and invokes `onActivateItem`.
   */
  readonly activateMode?: 'second-tap' | 'immediate';
  /** Disables spring animations when reduced motion is enabled. */
  readonly reduceMotion?: boolean;
  /** Optional vertical padding overrides. */
  readonly topPadding?: number;
  readonly bottomPadding?: number;
  /** Invoked whenever the fluid shell moves to a different card index. */
  readonly onFocusChange?: (index: number) => void;
  /** Invoked when a card is activated (opened), carrying its wall-local cell rectangle for hero handoff. */
  readonly onActivateItem?: (index: number, rect: GlassFluidShellRect) => void;
  /** Invoked on long-press of a card (e.g. to open context actions). */
  readonly onLongPressItem?: (index: number) => void;
  /** Renders the inner content of card `ctx.index`. */
  readonly renderItem: (ctx: GlassFluidShellItemContext) => void;
}

interface GlassFluidShellWallState {
  /** Card index currently wrapped by the leading glass shell. */
  at: number;
  /** Card index where the trailing piece of glass still rests. */
  tail: number;
  /** Measured width from `onLayout` when `viewModel.width` is omitted. */
  measuredWidth: number;
}

const DEFAULT_MERGE_GROUP = 41;
const FALLBACK_WIDTH = 375;

/**
 * Fluid Shell Wall (`流体壳`):
 * One continuous crystal `LiquidGlass` shell shared across an entire wall of cards.
 * As focus moves from card to card (by scrubbing or tapping), the shell springs ahead
 * while a trailing glass piece follows after `tailDelayMs`, merging via `mergeGroup`
 * into an organic liquid-morphing capsule before settling cleanly around the target card.
 */
export class GlassFluidShellWall extends StatefulComponent<GlassFluidShellWallViewModel, GlassFluidShellWallState> {
  state: GlassFluidShellWallState = { at: 0, tail: 0, measuredWidth: 0 };

  private readonly following = new GlassTask(this);
  private wasAt = 0;
  private longPressedIndex: number | undefined;

  private readonly drag = new DragGesture(this, {
    onBegin: ({ x, y }) => {
      if (!this.viewModel.scrubEnabled || this.viewModel.count <= 0) return;
      this.longPressedIndex = undefined;
      this.wasAt = this.state.at;
      this.goTo(this.indexUnder(x, y));
    },
    onMove: ({ x, y }) => {
      if (!this.viewModel.scrubEnabled || this.viewModel.count <= 0) return;
      this.goTo(this.indexUnder(x, y));
    },
    onEnd: ({ x, y, deltaX, deltaY }) => {
      if (!this.viewModel.scrubEnabled || this.viewModel.count <= 0) return;
      const under = this.indexUnder(x, y);
      const tokens = this.resolvedTokens();
      if (Math.hypot(deltaX, deltaY) < tokens.tapSlop && this.longPressedIndex !== under) {
        if (this.viewModel.activateMode === 'immediate' || under === this.wasAt) {
          this.viewModel.onActivateItem?.(under, fluidShellCellRect(this.currentLayout(), under));
        }
      }
    },
  });

  onCreate(): void {
    const initial = this.clampedIndex(this.viewModel.focusedIndex ?? this.viewModel.initialFocusedIndex ?? 0);
    if (initial !== this.state.at) {
      this.setState({ at: initial, tail: initial });
    }
  }

  onViewModelUpdate(previous?: Readonly<GlassFluidShellWallViewModel>): void {
    const maxIndex = Math.max(0, this.viewModel.count - 1);
    if (this.viewModel.focusedIndex !== undefined && this.viewModel.focusedIndex !== previous?.focusedIndex) {
      this.goTo(this.clampedIndex(this.viewModel.focusedIndex), false);
    } else if (this.state.at > maxIndex || this.state.tail > maxIndex) {
      const clamped = clamp(this.state.at, 0, maxIndex);
      this.setState({ at: clamped, tail: clamped });
    }
  }

  private clampedIndex(index: number): number {
    return this.viewModel.count > 0 ? clamp(index, 0, this.viewModel.count - 1) : 0;
  }

  private resolvedTokens(): GlassFluidShellTokens {
    return fluidShellTokens(this.viewModel.dark, this.viewModel.tokens);
  }

  private resolvedWidth(): number {
    if (this.viewModel.width && this.viewModel.width > 0) return this.viewModel.width;
    if (this.state.measuredWidth > 0) return this.state.measuredWidth;
    return FALLBACK_WIDTH;
  }

  private currentLayout() {
    const { count, columns, topPadding, bottomPadding } = this.viewModel;
    return computeFluidShellGridLayout(this.resolvedWidth(), count, this.resolvedTokens(), {
      columns,
      topPadding,
      bottomPadding,
    });
  }

  private indexUnder(x: number, y: number): number {
    return fluidShellIndexAt(this.currentLayout(), this.viewModel.count, x, y);
  }

  private goTo(next: number, notify = true): void {
    const at = this.clampedIndex(next);
    if (at === this.state.at) return;
    const tokens = this.resolvedTokens();
    if (this.viewModel.reduceMotion) {
      this.following.cancel();
      this.setState({ at, tail: at });
    } else {
      this.animate(GlassMotion.bouncy, () => this.setState({ at }));
      this.following.after(tokens.tailDelayMs, () => {
        this.animate(GlassMotion.settle, () => this.setState({ tail: at }));
      });
    }
    if (notify) {
      this.viewModel.onFocusChange?.(at);
    }
  }

  private handleCardTap(index: number): void {
    if (this.longPressedIndex === index) {
      this.longPressedIndex = undefined;
      return;
    }
    const wasFocused = index === this.state.at;
    if (!wasFocused) {
      this.goTo(index);
      if (this.viewModel.activateMode === 'immediate') {
        this.viewModel.onActivateItem?.(index, fluidShellCellRect(this.currentLayout(), index));
      }
      return;
    }
    this.viewModel.onActivateItem?.(index, fluidShellCellRect(this.currentLayout(), index));
  }

  private renderShellPiece(key: string, rect: GlassFluidShellRect, borderRadius: number, tokens: GlassFluidShellTokens): void {
    const optics = tokens.shellOptics;
    // Of the overlay layer, to show the card under it: in the content layer it would show the page's background instead.
    <LiquidGlass
      key={key}
      compositorLayer="overlay"
      mergeGroup={this.viewModel.mergeGroup ?? DEFAULT_MERGE_GROUP}
      position="absolute"
      zIndex={4}
      left={rect.left}
      top={rect.top}
      width={rect.width}
      height={rect.height}
      borderRadius={borderRadius}
      glassMode={optics.glassMode}
      glassMaterial={optics.glassMaterial}
      glassBlurRadius={optics.glassBlurRadius}
      glassTint={optics.glassTint}
      bevelWidth={optics.bevelWidth}
      refractStrength={optics.refractStrength}
      rimIntensity={optics.rimIntensity}
      touchEnabled={false}
    />;
  }

  onRender(): void {
    const { count, itemKeys, scrubEnabled, onLongPressItem, renderItem } = this.viewModel;
    const tokens = this.resolvedTokens();
    const layout = this.currentLayout();
    const at = this.clampedIndex(this.state.at);
    const tail = this.clampedIndex(this.state.tail);
    const useScrub = !!scrubEnabled && count > 0;

    <view
      width={this.viewModel.width ?? '100%'}
      height={layout.totalHeight}
      onLayout={frame => {
        if (!this.viewModel.width && frame.width > 0 && Math.abs(frame.width - this.state.measuredWidth) >= 1) {
          this.setState({ measuredWidth: frame.width });
        }
      }}
      {...(useScrub ? this.drag.handlers : {})}
    >
      {Array.from({ length: count }, (_, i) => {
        const cell = fluidShellCellRect(layout, i);
        const focused = i === at;
        const key = itemKeys?.[i] ?? `fluid-shell-item-${i}`;
        const palette = fluidShellPaletteFor(key);
        <view
          key={key}
          position="absolute"
          left={cell.left}
          top={cell.top}
          width={cell.width}
          height={cell.height}
          zIndex={focused ? 2 : 1}
          scaleX={focused ? tokens.activeScale : 1}
          scaleY={focused ? tokens.activeScale : 1}
          borderRadius={tokens.cardRadius}
          slowClipping={true}
          accessibilityStateSelected={focused}
          onTouchStart={() => {
            if (this.longPressedIndex === i) this.longPressedIndex = undefined;
          }}
          onTap={!useScrub ? () => this.handleCardTap(i) : undefined}
          onLongPress={
            onLongPressItem
              ? event => {
                  if (event.state === TouchEventState.Started) {
                    this.longPressedIndex = i;
                    onLongPressItem(i);
                  }
                }
              : undefined
          }
        >
          {renderItem({
            index: i,
            focused,
            width: cell.width,
            height: cell.height,
            radius: tokens.cardRadius,
            palette,
          })}
          <view
            key="inactive-scrim"
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor={tokens.inactiveScrim}
            opacity={focused ? 0 : 1}
            touchEnabled={false}
          />
        </view>;
      })}

      {count > 0 && (() => {
        const shellRect = fluidShellRectAround(fluidShellCellRect(layout, at), tokens);
        const tailRect = fluidShellTailRect(fluidShellRectAround(fluidShellCellRect(layout, tail), tokens), tokens);
        this.renderShellPiece('fluid-shell-head', shellRect, tokens.cardRadius + tokens.rimWidth, tokens);
        this.renderShellPiece('fluid-shell-tail', tailRect, tokens.cardRadius, tokens);
      })()}
    </view>;
  }
}
