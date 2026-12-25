import { StatefulComponent } from 'valdi_core/src/Component';
import { setTimeoutInterruptible } from 'valdi_core/src/SetTimeout';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme, darkGlassTheme, lightGlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export type GlassPopoverAnchorOrigin = 'bottom-left' | 'bottom-right' | 'top-left' | 'top-right';

export interface GlassPopoverViewModel {
  /** Single source of truth for whether the popover is presented. */
  readonly open: boolean;
  /** Width of the popover card in points. */
  readonly width: number;
  /** Corner radius of the LiquidGlass card. Defaults to `GLASS_METRICS.radius.panel`. */
  readonly borderRadius?: number;
  /** Corner the popover grows from and recedes toward. Defaults to `bottom-left`. */
  readonly anchorOrigin?: GlassPopoverAnchorOrigin;
  /**
   * Optional multi-page identifier. When `pageKey` changes while `open` is true,
   * the inner page slot performs a directional cross-fade + slide while the outer
   * LiquidGlass card stays anchored and solid.
   */
  readonly pageKey?: string;
  /** Slide direction for `pageKey` transitions: `1` pushes forward, `-1` pops back. */
  readonly pageDirection?: 1 | -1;
  /** Material tier of the glass. Defaults to `liquid`. */
  readonly glassMaterial?: GlassMaterial;
  /** Optional dark-mode fallback when no surrounding `GlassThemeProvider` is present. */
  readonly dark?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  readonly theme?: GlassTheme;
  /** Fired once the exit spring completes and the popover unmounts. */
  readonly onClosed?: () => void;
  readonly children?: unknown;
}

type PopoverPhase = 'closed' | 'entering' | 'open' | 'exiting';

interface GlassPopoverState {
  readonly phase: PopoverPhase;
  readonly pageOpacity: number;
  readonly pageOffsetX: number;
}

const EXIT_UNMOUNT_MS = 220;
const FRAME_COMMIT_MS = 16;

function closedOffset(origin: GlassPopoverAnchorOrigin): { readonly x: number; readonly y: number } {
  switch (origin) {
    case 'bottom-right':
      return { x: 8, y: 12 };
    case 'top-left':
      return { x: -8, y: -12 };
    case 'top-right':
      return { x: 8, y: -12 };
    case 'bottom-left':
    default:
      return { x: -8, y: 12 };
  }
}

/**
 * Standard anchored Liquid Glass popover with unified open/dismiss opacity+scale physics
 * and built-in multi-page directional transitions (`pageKey` / `pageDirection`).
 *
 * The entire `LiquidGlass` card and its content animate together as one optical surface
 * on both enter and exit, so the card never flashes empty or shrinks as a blank shell.
 */
export class GlassPopover extends StatefulComponent<GlassPopoverViewModel, GlassPopoverState> {
  state: GlassPopoverState = {
    phase: 'closed',
    pageOpacity: 1,
    pageOffsetX: 0,
  };

  private readonly themeSource = new GlassThemeSource(this);
  private frameTimer: number | null = null;
  private exitTimer: number | null = null;

  private clearFrameTimer(): void {
    if (this.frameTimer !== null) {
      clearTimeout(this.frameTimer);
      this.frameTimer = null;
    }
  }

  private clearExitTimer(): void {
    if (this.exitTimer !== null) {
      clearTimeout(this.exitTimer);
      this.exitTimer = null;
    }
  }

  onCreate(): void {
    if (this.viewModel.open) {
      this.state = { phase: 'open', pageOpacity: 1, pageOffsetX: 0 };
    }
  }

  onViewModelUpdate(prev?: Readonly<GlassPopoverViewModel>): void {
    const open = Boolean(this.viewModel.open);
    const wasOpen = Boolean(prev?.open);

    if (open && !wasOpen) {
      this.clearFrameTimer();
      this.clearExitTimer();
      if (this.state.phase === 'exiting' || this.state.phase === 'open') {
        this.animate(GlassMotion.open, () => {
          this.setState({ phase: 'open', pageOpacity: 1, pageOffsetX: 0 });
        });
      } else {
        this.setState({ phase: 'entering', pageOpacity: 1, pageOffsetX: 0 });
        this.frameTimer = setTimeoutInterruptible(() => {
          this.frameTimer = null;
          if (this.isDestroyed() || !this.viewModel.open) return;
          this.animate(GlassMotion.open, () => {
            this.setState({ phase: 'open' });
          });
        }, FRAME_COMMIT_MS);
      }
      return;
    }

    if (!open && wasOpen) {
      this.clearFrameTimer();
      this.clearExitTimer();
      if (this.state.phase === 'closed') return;
      // Keep pageOpacity=1 so the entire glass card + content fade and scale out together.
      this.animate(GlassMotion.dismiss, () => {
        this.setState({ phase: 'exiting', pageOpacity: 1, pageOffsetX: 0 });
      });
      this.exitTimer = setTimeoutInterruptible(() => {
        this.exitTimer = null;
        if (this.isDestroyed() || this.viewModel.open) return;
        this.setState({ phase: 'closed', pageOpacity: 1, pageOffsetX: 0 });
        this.viewModel.onClosed?.();
      }, EXIT_UNMOUNT_MS);
      return;
    }

    if (
      open &&
      wasOpen &&
      this.state.phase === 'open' &&
      this.viewModel.pageKey !== undefined &&
      prev?.pageKey !== undefined &&
      this.viewModel.pageKey !== prev.pageKey
    ) {
      this.clearFrameTimer();
      const dir = this.viewModel.pageDirection ?? 1;
      this.setState({ pageOpacity: 0.01, pageOffsetX: dir * 12 });
      this.frameTimer = setTimeoutInterruptible(() => {
        this.frameTimer = null;
        if (this.isDestroyed() || !this.viewModel.open) return;
        this.animate(GlassMotion.select, () => {
          this.setState({ pageOpacity: 1, pageOffsetX: 0 });
        });
      }, FRAME_COMMIT_MS);
    }
  }

  onDestroy(): void {
    this.clearFrameTimer();
    this.clearExitTimer();
  }

  onRender(): void {
    const { phase, pageOpacity, pageOffsetX } = this.state;
    if (phase === 'closed') return;

    const {
      width,
      borderRadius = GLASS_METRICS.radius.panel,
      anchorOrigin = 'bottom-left',
      glassMaterial,
      dark,
    } = this.viewModel;
    const explicitTheme =
      this.viewModel.theme ?? (dark !== undefined ? (dark ? darkGlassTheme() : lightGlassTheme()) : undefined);
    const theme = this.themeSource.resolve(explicitTheme);
    const shown = phase === 'open';
    const closed = closedOffset(anchorOrigin);

    <view
      key="glass-popover-card"
      width={width}
      opacity={shown ? 1 : 0}
      scaleX={shown ? 1 : 0.90}
      scaleY={shown ? 1 : 0.88}
      translationX={shown ? 0 : closed.x}
      translationY={shown ? 0 : closed.y}
      touchEnabled={shown}
    >
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="100%"
        borderRadius={borderRadius}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        slowClipping={true}
      >
        <view
          width="100%"
          opacity={pageOpacity}
          translationX={pageOffsetX}
        >
          <slot />
        </view>
      </LiquidGlass>
    </view>;
  }
}
