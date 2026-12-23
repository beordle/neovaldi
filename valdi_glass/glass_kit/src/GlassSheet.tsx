import { StatefulComponent } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { sheetPresence } from './GlassGeometry';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { margin: MARGIN, grabberWidth, grabberHeight, grabberGap } = GLASS_CONTROL_SIZES.sheet;
/** How far beyond the screen edge the closed sheet travels, past its own height. */
const PARKED_MARGIN = GLASS_METRICS.space(8);
/** The blur and the bend of the sheet at rest; both fade as it is dragged away. */
const REST_BLUR = 1.85;
const LEAST_BLUR = 0.15;
const REST_REFRACTION = 20;

export interface GlassSheetViewModel {
  open: boolean;
  /** Called when the area outside the sheet is tapped, and when the sheet is dragged away. */
  onDismiss: () => void;
  /** Height of the sheet above the strip the system covers, its padding and its grabber included. */
  height: number;
  /** Height of the strip covered by system UI at the bottom; the sheet extends through it. Defaults to 0. */
  bottomInset?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What the sheet holds, laid out in a column under its grabber. */
  children?: unknown;
}

interface GlassSheetState {
  /** Offset under the finger: positive is down, negative is stretched up. */
  dragOffset: number;
}

/**
 * A sheet that rises from the bottom of a dimmed screen and holds what it is given, under a
 * grabber. It follows a downward drag one to one, resists an upward one, and is dismissed when
 * released far enough down; its blur and bend fade as it goes. It follows `open`; change it
 * inside `animate` to have it slide. Place it as `GlassOverlay` is placed.
 */
export class GlassSheet extends StatefulComponent<GlassSheetViewModel, GlassSheetState> {
  state: GlassSheetState = { dragOffset: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onDragOffsetChange = (dragOffset: number): void => {
    this.setState({ dragOffset });
  };

  onRender(): void {
    const { open, onDismiss, height, glassMaterial } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const bottomInset = this.viewModel.bottomInset ?? 0;
    const presence = sheetPresence(open, this.state.dragOffset, height);
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="bottom"
      scrimColor={theme.sheetScrim}
      transition="slide"
      travel={height + bottomInset + PARKED_MARGIN}
      dragToDismiss={true}
      onDragOffsetChange={this.onDragOffsetChange}
    >
      <LiquidGlass
        {...GlassMaterials.sheet}
        alignSelf="stretch"
        marginLeft={MARGIN}
        marginRight={MARGIN}
        height={height + bottomInset}
        borderRadius={GLASS_METRICS.radius.panel}
        glassBlurRadius={Math.max(LEAST_BLUR, REST_BLUR * presence)}
        glassTint={theme.panelTint}
        refractStrength={REST_REFRACTION * presence}
        glassMaterial={glassMaterial}
        flexDirection="column"
        padding={GLASS_METRICS.spacing.panelPadding}
      >
        <view
          width={grabberWidth}
          height={grabberHeight}
          borderRadius={pillRadius(grabberHeight)}
          backgroundColor={theme.controlFill}
          alignSelf="center"
          marginBottom={grabberGap}
        />
        <slot />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
