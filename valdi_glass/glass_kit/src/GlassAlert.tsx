import { Component } from 'valdi_core/src/Component';
import { GlassAction } from './GlassAction';
import { GlassMaterial } from './GlassAttributes';
import { GlassButton } from './GlassButton';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_WIDTH = GLASS_METRICS.space(75);

export interface GlassAlertViewModel {
  open: boolean;
  /** Called when the area outside the alert is tapped. An action that closes the alert does so itself. */
  onDismiss: () => void;
  title: string;
  /** Lines under the title, each drawn centred on a line of its own. */
  message?: string[];
  /** The buttons, side by side in equal shares: the one that cancels first. */
  actions: GlassAction[];
  /** Width of the dialog, which never exceeds the screen. Defaults to 300. */
  width?: number;
  /** Height of the dialog. Defaults to that of what is in it. */
  height?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A dialog in the middle of the screen that asks one question: a title, a few lines and a row of
 * buttons, over a dimmed screen. It follows `open`; change it inside `animate` to have it fade
 * in and out. Place it as `GlassOverlay` is placed.
 */
export class GlassAlert extends Component<GlassAlertViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { open, onDismiss, title, actions, height, glassMaterial } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { radius, spacing, type } = GLASS_METRICS;
    const width = this.viewModel.width ?? DEFAULT_WIDTH;
    const textWidth = width - spacing.panelPadding * 2;
    const message = this.viewModel.message ?? [];
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={theme.modalScrim}>
      <LiquidGlass
        {...GlassMaterials.modal}
        width={width}
        maxWidth="100%"
        height={height}
        borderRadius={radius.panel}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        <label
          {...type.headline}
          value={title}
          textAlign="center"
          color={theme.primaryText}
          width={textWidth}
          marginBottom={message.length > 0 ? spacing.gap : spacing.panelPadding}
        />
        {message.forEach((line, index) => {
          <label
            {...type.label}
            value={line}
            textAlign="center"
            color={theme.secondaryText}
            width={textWidth}
            marginBottom={index === message.length - 1 ? spacing.panelPadding : undefined}
          />;
        })}
        <layout flexDirection="row">
          {actions.forEach((action, index) => {
            <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={index < actions.length - 1 ? spacing.gap : undefined}>
              <GlassButton label={action.title} role={action.role} enabled={action.enabled} onTap={action.onTap} theme={theme} />
            </layout>;
          })}
        </layout>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
