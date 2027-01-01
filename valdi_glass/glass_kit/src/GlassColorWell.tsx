import { Component } from 'valdi_core/src/Component';
import { GlassColorPicker, GlassColorPickerLabels, colorPickerHeight } from './GlassColorPicker';
import { GLASS_METRICS, pillRadius, touchArea } from './GlassMetrics';
import { GlassPanelOpener } from './GlassPanelOpener';
import { GlassPressable } from './GlassPressable';
import { GlassSwatch } from './GlassSwatch';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const SIZE = GLASS_METRICS.height.pill;
const RING_WIDTH = 2;
/** The colour inside the ring, and the gap that sets it off. */
const DOT_SIZE = SIZE - 8;
const PICKER_WIDTH = GLASS_METRICS.space(70);

export interface GlassColorWellViewModel {
  /** The colour, `#RRGGBB`. */
  value: string;
  /** From 0 to 1. Given it, the picker has a slider for it. */
  opacity?: number;
  /** Called continuously while the colour changes, with the opacity as well: 1 when the well has none. */
  onChange: (value: string, opacity: number) => void;
  /** Called once a colour is settled on; see `GlassColorPicker`. */
  onCommit?: (value: string, opacity: number) => void;
  /** Colours of the app's own to offer in the picker. */
  swatches?: readonly string[];
  /** What the picker calls its parts. */
  labels: GlassColorPickerLabels;
  /** What the colour is for, as a screen reader says it. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. The panel takes the theme around the host. */
  theme?: GlassTheme;
}

/**
 * A round button that shows a colour and opens a `GlassColorPicker` to change it. It is flat, for
 * a glass surface; the picker is in the app's one panel, which needs a `GlassPanelProvider` and a
 * `GlassPanelHost`. Without them the button shows its colour and opens nothing.
 */
export class GlassColorWell extends Component<GlassColorWellViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private readonly panel = new GlassPanelOpener(this, {
    panelSize: () => ({
      width: PICKER_WIDTH,
      height: colorPickerHeight(this.viewModel.swatches?.length, this.viewModel.opacity !== undefined),
    }),
    renderPanel: theme => {
      const { value, opacity, onChange, onCommit, swatches, labels } = this.viewModel;
      <GlassColorPicker
        value={value}
        opacity={opacity}
        onChange={onChange}
        onCommit={onCommit}
        swatches={swatches}
        labels={labels}
        theme={theme}
      />;
    },
  });

  onViewModelUpdate(): void {
    this.panel.changed(this.viewModel.enabled !== false);
  }

  onRender(): void {
    const { value, opacity, accessibilityLabel, enabled } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassPressable
      width={SIZE}
      height={SIZE}
      borderRadius={pillRadius(SIZE)}
      {...touchArea(SIZE, SIZE)}
      borderWidth={RING_WIDTH}
      borderColor={value}
      justifyContent="center"
      alignItems="center"
      enabled={enabled}
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={value.toUpperCase()}
      onLayout={this.panel.onLayout}
      onTap={this.panel.onTap}
    >
      <GlassSwatch color={value} opacity={opacity} size={DOT_SIZE} theme={theme} />
    </GlassPressable>;
  }
}
