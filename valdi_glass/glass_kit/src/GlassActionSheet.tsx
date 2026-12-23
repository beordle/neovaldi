import { Component } from 'valdi_core/src/Component';
import { GlassAction } from './GlassAction';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { GlassMenuRow } from './GlassMenuRow';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const CANCEL_HEIGHT = GLASS_CONTROL_SIZES.actionSheet.cancelHeight;
/** Between the cancel pill and the bottom of the screen, above what the system covers. */
const EDGE_GAP = GLASS_METRICS.space(6);
/** The share of the screen's width the sheet takes. */
const WIDTH = '92%';

export interface GlassActionSheetViewModel {
  open: boolean;
  /** Called when the cancel pill or the area outside the sheet is tapped. An action that closes the sheet does so itself. */
  onDismiss: () => void;
  /** A line above the actions that says what they act on. */
  title?: string;
  actions: GlassAction[];
  /** What the pill under the list says: the kit has no words of its own. */
  cancelLabel: string;
  /** Height of the strip covered by system UI at the bottom, which the sheet stays above. Defaults to 0. */
  bottomInset?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A list of actions rising from the bottom of a dimmed screen, with a pill under it that cancels.
 * It follows `open`; change it inside `animate` to have it fade in and out. Place it as
 * `GlassOverlay` is placed.
 */
export class GlassActionSheet extends Component<GlassActionSheetViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { open, onDismiss, title, actions, cancelLabel, glassMaterial } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { radius, spacing, type } = GLASS_METRICS;
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="bottom"
      scrimColor={theme.modalScrim}
      edgeInset={EDGE_GAP + (this.viewModel.bottomInset ?? 0)}
    >
      <LiquidGlass
        {...GlassMaterials.sheet}
        width={WIDTH}
        marginBottom={spacing.gap}
        borderRadius={radius.panel}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        {title !== undefined ? (
          <label {...type.label} value={title} textAlign="center" color={theme.secondaryText} width="100%" marginBottom={spacing.gap} />
        ) : undefined}
        {actions.forEach((action, index) => {
          const last = index === actions.length - 1;
          <GlassMenuRow
            icon={action.icon}
            title={action.title}
            role={action.role}
            enabled={action.enabled}
            centered={true}
            divided={!last}
            marginBottom={last ? 0 : spacing.rowGap}
            onTap={action.onTap}
          />;
        })}
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.menu}
        width={WIDTH}
        height={CANCEL_HEIGHT}
        borderRadius={pillRadius(CANCEL_HEIGHT)}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        justifyContent="center"
        alignItems="center"
        accessibilityCategory="button"
        accessibilityLabel={cancelLabel}
        onTap={onDismiss}
      >
        <label {...type.headline} value={cancelLabel} textAlign="center" color={theme.accentText} width={GLASS_METRICS.space(30)} />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
