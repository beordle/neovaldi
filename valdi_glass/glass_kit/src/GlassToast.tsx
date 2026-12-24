import { Component } from 'valdi_core/src/Component';
import { GlassAction } from './GlassAction';
import { GlassMaterial } from './GlassAttributes';
import { clearOfKeyboard, GlassKeyboard, GlassKeyboardProvider } from './GlassKeyboard';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { GlassPillButton } from './GlassPillButton';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const HEIGHT = GLASS_METRICS.height.bar;
/** How far beyond the screen edge the closed toast travels, past its own height. */
const PARKED_MARGIN = GLASS_METRICS.space(6);
/** Room for the message, which is short: a toast says one thing. */
const MESSAGE_WIDTH = GLASS_METRICS.space(45);

export interface GlassToastViewModel {
  open: boolean;
  /** Called when the toast is swept back down. Without it the toast takes no drag. */
  onDismiss?: () => void;
  message: string;
  /** A pill after the message: what can still be done about what the toast reports, such as undoing it. */
  action?: GlassAction;
  /**
   * Distance from the bottom of the screen, which puts the toast above a dock or a tab bar. Defaults
   * to 0. While the on-screen keyboard covers that place, the toast is above the keyboard instead.
   */
  bottom?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A capsule that rises from the bottom of the screen to report one thing, beside whatever else
 * is showing: the screen stays in use. It does not leave by itself: its owner closes it, after a
 * while or when its action is taken. It follows `open`; change it inside `animate` to have it
 * slide. Place it as `GlassOverlay` is placed.
 */
export class GlassToast extends Component<GlassToastViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly keyboard = new GlassStoreReader<GlassKeyboard | undefined>(this, GlassKeyboardProvider);

  onRender(): void {
    const { open, onDismiss, message, action, glassMaterial } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const bottom = Math.max(this.viewModel.bottom ?? 0, clearOfKeyboard(this.keyboard.read()));
    <GlassOverlay open={open} placement="bottom" modal={false} edgeInset={bottom} transition="slide" travel={HEIGHT + bottom + PARKED_MARGIN} onDismiss={onDismiss} dragToDismiss={onDismiss !== undefined}>
      <LiquidGlass
        {...GlassMaterials.menu}
        width="84%"
        height={HEIGHT}
        borderRadius={pillRadius(HEIGHT)}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        paddingLeft={GLASS_METRICS.space(4)}
        // The pill is concentric with the end of the capsule.
        paddingRight={(HEIGHT - GLASS_METRICS.height.pill) / 2}
      >
        <label {...GLASS_METRICS.type.bodyStrong} value={message} color={theme.primaryText} width={MESSAGE_WIDTH} />
        {action !== undefined ? (
          <GlassPillButton label={action.title} role={action.role ?? 'accent'} enabled={action.enabled} onTap={action.onTap} />
        ) : undefined}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
