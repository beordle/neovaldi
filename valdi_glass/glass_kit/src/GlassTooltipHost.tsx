import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassAnchorBounds, placeBeside } from './GlassAnchor';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { GlassTooltipPresentation, GlassTooltipProvider, GlassTooltipStore } from './GlassTooltipStore';

const { radius, spacing, type } = GLASS_METRICS;

/** The widest a tooltip is before its text goes on to another line: 60 units. */
const MAX_WIDTH = GLASS_METRICS.space(60);
const PADDING_VERTICAL = GLASS_METRICS.space(1.5);

export interface GlassTooltipHostViewModel {
  /** What a tooltip keeps to the edges of the screen, over and above system UI. `side` defaults to 12, the others to 0. */
  top?: number;
  bottom?: number;
  side?: number;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassTooltipHostState {
  width: number;
  height: number;
  /** The size of the tooltip, once it has been laid out, and which one it was. */
  bubble?: { serial: number; width: number; height: number };
  /** The tooltip that is in its place and may be seen. */
  placed?: number;
}

/**
 * Where the app's tooltip shows: one for the app, inside its `GlassTooltipProvider`, over
 * everything. It takes no touches and no focus.
 */
export class GlassTooltipHost extends StatefulComponent<GlassTooltipHostViewModel, GlassTooltipHostState> {
  state: GlassTooltipHostState = { width: 0, height: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly tooltips = new GlassStoreReader<GlassTooltipPresentation | undefined, GlassTooltipStore>(this, GlassTooltipProvider);

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
      // The control is no longer where the tooltip was told it is.
      this.tooltips.store?.dismiss();
    }
  };

  private onBubbleLayout = (frame: ElementFrame): void => {
    const serial = this.tooltips.read()?.serial;
    const { bubble } = this.state;
    if (serial === undefined || (bubble?.serial === serial && bubble.width === frame.width && bubble.height === frame.height)) {
      return;
    }
    this.setState({ bubble: { serial, width: frame.width, height: frame.height } });
    if (this.state.placed !== serial) {
      // In its place first, unseen, so that it fades in there.
      this.animate(GlassMotion.open, () => this.setState({ placed: serial }));
    }
  };

  onRender(): void {
    const tooltip = this.tooltips.read();
    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={false} onLayout={this.onLayout}>
      {tooltip !== undefined && this.state.width > 0 ? this.renderBubble(tooltip) : undefined}
    </view>;
  }

  private renderBubble({ serial, open, anchor, text, shortcut, side }: GlassTooltipPresentation): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { width, height, bubble, placed } = this.state;
    const bounds: GlassAnchorBounds = {
      width,
      height,
      top: this.viewModel.top ?? 0,
      bottom: this.viewModel.bottom ?? 0,
      side: this.viewModel.side ?? spacing.cardGap,
    };
    const size = bubble?.serial === serial ? bubble : undefined;
    const place = size === undefined ? undefined : placeBeside(anchor, size.width, size.height, bounds, spacing.gap, side ?? 'top');
    <LiquidGlass
      {...GlassMaterials.chip}
      // Another surface for each, so that one does not travel from where the last one was.
      key={`tooltip${serial}`}
      position="absolute"
      left={place?.left ?? 0}
      top={place?.top ?? 0}
      maxWidth={Math.min(MAX_WIDTH, width - bounds.side * 2)}
      borderRadius={radius.inset}
      glassTint={theme.panelTint}
      glassMaterial={this.viewModel.glassMaterial}
      opacity={open && placed === serial ? 1 : 0}
      paddingLeft={spacing.tilePadding}
      paddingRight={spacing.tilePadding}
      paddingTop={PADDING_VERTICAL}
      paddingBottom={PADDING_VERTICAL}
      flexDirection="row"
      alignItems="center"
      accessibilityNavigation="ignored"
      onLayout={this.onBubbleLayout}
    >
      <label font={type.label.font} value={text} color={theme.primaryText} numberOfLines={0} flexShrink={1} />
      {shortcut !== undefined ? (
        <label key="shortcut" font={type.label.font} value={shortcut} color={theme.secondaryText} marginLeft={spacing.gap} />
      ) : undefined}
    </LiquidGlass>;
  }
}
