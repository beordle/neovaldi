import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassAnchorBounds, hangFrom } from './GlassAnchor';
import { GlassMaterial } from './GlassAttributes';
import { GlassKeyboard, GlassKeyboardProvider } from './GlassKeyboard';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { GlassPanelPresentation, GlassPanelProvider, GlassPanelStore, panelLift } from './GlassPanelStore';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { radius, spacing } = GLASS_METRICS;

/** The space between the control and its panel. */
const ANCHOR_GAP = spacing.gap;
const PADDING = spacing.menuPadding;

export interface GlassPanelHostViewModel {
  /** What the panel keeps to the edges of the screen, over and above system UI. `side` defaults to 12, the others to 0. */
  top?: number;
  bottom?: number;
  side?: number;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassPanelHostState {
  width: number;
  height: number;
}

/**
 * Where the panel of whichever field is open shows: one for the app, inside its
 * `GlassPanelProvider`, over everything, beside its `GlassSelectHost`. While no panel is open it
 * takes no touches.
 *
 * The panel hangs from its field, or above it where there is no room underneath, scrolls when the
 * screen is too low for it, stays clear of the keyboard, and closes when the screen changes size.
 */
export class GlassPanelHost extends StatefulComponent<GlassPanelHostViewModel, GlassPanelHostState> {
  state: GlassPanelHostState = { width: 0, height: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly panels = new GlassStoreReader<GlassPanelPresentation | undefined, GlassPanelStore>(this, GlassPanelProvider);
  private readonly keyboard = new GlassStoreReader<GlassKeyboard | undefined>(this, GlassKeyboardProvider);

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };

  private onDismiss = (): void => this.panels.store?.dismiss();

  onRender(): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const panel = this.panels.read();
    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={false} onLayout={this.onLayout} />;
    <GlassOverlay open={panel !== undefined && panel.open} onDismiss={this.onDismiss} placement="free" anchored={true}>
      {panel !== undefined && this.state.width > 0 ? this.renderPanel(panel, theme) : undefined}
    </GlassOverlay>;
  }

  private renderPanel(panel: GlassPanelPresentation, theme: GlassTheme): void {
    const { top, bottom, side, glassMaterial } = this.viewModel;
    const bounds: GlassAnchorBounds = {
      width: this.state.width,
      height: this.state.height,
      top: top ?? 0,
      bottom: bottom ?? 0,
      side: side ?? spacing.cardGap,
    };
    const { anchor, serial, source } = panel;
    const keyboard = this.keyboard.read();
    const content = source.panelSize();
    const width = Math.min(content.width + PADDING * 2, bounds.width - bounds.side * 2);
    // Unlike a list, a panel is laid over its control before it is cut short: it is to be seen whole.
    const height = Math.min(content.height + PADDING * 2, bounds.height - bounds.top - bounds.bottom);
    const scrolls = height < content.height + PADDING * 2;
    const place = hangFrom(anchor, width, height, bounds, ANCHOR_GAP);
    <LiquidGlass
      {...GlassMaterials.sheet}
      // Another surface for each panel, so that one does not travel from where the last one hung.
      key={`panel${serial}`}
      position="absolute"
      left={place.left}
      top={place.top}
      width={width}
      height={height}
      translationY={-panelLift(place.top, place.top + height, keyboard, bounds)}
      borderRadius={radius.panel}
      glassTint={theme.panelTint}
      glassMaterial={glassMaterial}
      padding={PADDING}
      flexDirection="column"
    >
      {scrolls ? (
        <scroll key="scroll" width="100%" flexGrow={1} flexShrink={1} flexBasis={0} bounces={false}>
          <layout width="100%" height={content.height} flexDirection="column">
            {source.renderPanel(theme)}
          </layout>
        </scroll>
      ) : (
        <layout key="content" width="100%" height={content.height} flexDirection="column">
          {source.renderPanel(theme)}
        </layout>
      )}
    </LiquidGlass>;
  }
}
