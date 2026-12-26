import { StatefulComponent } from 'valdi_core/src/Component';
import { setTimeoutInterruptible } from 'valdi_core/src/SetTimeout';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { MORPH_ROUND_RADIUS } from './GlassMenuMorph';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme, darkGlassTheme, lightGlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export type GlassPopoverAnchorOrigin = 'bottom-left' | 'bottom-right' | 'top-left' | 'top-right';

export interface GlassPopoverViewModel {
  /** Single source of truth for whether the popover is presented. */
  readonly open: boolean;
  /** Width of the popover card in points. */
  readonly width: number;
  /** Corner radius of the LiquidGlass card when open. Defaults to `GLASS_METRICS.radius.panel`. */
  readonly borderRadius?: number;
  /** Corner the popover grows from and shrinks back toward. Defaults to `bottom-left`. */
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
  /** Fired once the shrink spring completes and the popover unmounts. */
  readonly onClosed?: () => void;
  readonly children?: unknown;
}

type PopoverPhase = 'closed' | 'entering' | 'open' | 'exiting';

interface GlassPopoverState {
  readonly phase: PopoverPhase;
  readonly pageOpacity: number;
  readonly pageOffsetX: number;
  readonly pageBlur: number;
}

const EXIT_UNMOUNT_MS = 240;
const FRAME_COMMIT_MS = 16;
/** Out-of-focus blur in points while rows morph out of / back into the trigger button (matches GlassMenuMorph). */
const ROWS_MORPH_BLUR = 5;

function closedOffset(origin: GlassPopoverAnchorOrigin): { readonly x: number; readonly y: number } {
  switch (origin) {
    case 'bottom-right':
      return { x: 18, y: 20 };
    case 'top-left':
      return { x: -18, y: -20 };
    case 'top-right':
      return { x: 18, y: -20 };
    case 'bottom-left':
    default:
      return { x: -18, y: 20 };
  }
}

/**
 * Standard anchored Liquid Glass popover powered by upstream `GlassMenuMorph` physics:
 * - Grows from a round pill (`MORPH_ROUND_RADIUS`) into the menu card with `GlassMotion.grow`
 *   and shrinks briskly back into its trigger with `GlassMotion.shrink`.
 * - Content defocuses smoothly via GPU `OpticalView` (`contentBlur`) while scaling with the glass,
 *   so the card never flashes empty or shrinks as a blank shell.
 * - Supports multi-page directional transitions (`pageKey` / `pageDirection`) while anchored.
 */
export class GlassPopover extends StatefulComponent<GlassPopoverViewModel, GlassPopoverState> {
  state: GlassPopoverState = {
    phase: 'closed',
    pageOpacity: 1,
    pageOffsetX: 0,
    pageBlur: 0,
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
      this.state = { phase: 'open', pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 };
    }
  }

  onViewModelUpdate(prev?: Readonly<GlassPopoverViewModel>): void {
    const open = Boolean(this.viewModel.open);
    const wasOpen = Boolean(prev?.open);

    if (open && !wasOpen) {
      this.clearFrameTimer();
      this.clearExitTimer();
      if (this.state.phase === 'exiting' || this.state.phase === 'open') {
        this.animate(GlassMotion.grow, () => {
          this.setState({ phase: 'open', pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 });
        });
      } else {
        this.setState({ phase: 'entering', pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 });
        this.frameTimer = setTimeoutInterruptible(() => {
          this.frameTimer = null;
          if (this.isDestroyed() || !this.viewModel.open) return;
          this.animate(GlassMotion.grow, () => {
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
      // Keep pageOpacity=1 so the entire glass card + defocused rows shrink back together.
      this.animate(GlassMotion.shrink, () => {
        this.setState({ phase: 'exiting', pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 });
      });
      this.exitTimer = setTimeoutInterruptible(() => {
        this.exitTimer = null;
        if (this.isDestroyed() || this.viewModel.open) return;
        this.setState({ phase: 'closed', pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 });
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
      this.setState({ pageOpacity: 0.01, pageOffsetX: dir * 12, pageBlur: 2.5 });
      this.frameTimer = setTimeoutInterruptible(() => {
        this.frameTimer = null;
        if (this.isDestroyed() || !this.viewModel.open) return;
        this.animate(GlassMotion.select, () => {
          this.setState({ pageOpacity: 1, pageOffsetX: 0, pageBlur: 0 });
        });
      }, FRAME_COMMIT_MS);
    }
  }

  onDestroy(): void {
    this.clearFrameTimer();
    this.clearExitTimer();
  }

  onRender(): void {
    const { phase, pageOpacity, pageOffsetX, pageBlur } = this.state;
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
      scaleX={shown ? 1 : 0.72}
      scaleY={shown ? 1 : 0.72}
      translationX={shown ? 0 : closed.x}
      translationY={shown ? 0 : closed.y}
      touchEnabled={shown}
    >
      <LiquidGlass
        {...(shown ? GlassMaterials.sheet : { ...GlassMaterials.chrome, edrSpecularGain: 1.4 })}
        width="100%"
        borderRadius={shown ? borderRadius : MORPH_ROUND_RADIUS}
        glassTint={shown ? theme.panelTint : theme.chromeTint}
        glassMaterial={glassMaterial}
        slowClipping={true}
      >
        <OpticalView
          width="100%"
          opacity={shown ? pageOpacity : 0}
          translationX={pageOffsetX}
          contentBlur={shown ? pageBlur : ROWS_MORPH_BLUR}
        >
          <slot />
        </OpticalView>
      </LiquidGlass>
    </view>;
  }
}
