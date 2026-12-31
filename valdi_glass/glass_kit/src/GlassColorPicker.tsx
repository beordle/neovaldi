import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { hexOf, withAlpha } from './GlassColor';
import { GlassColorPlane } from './GlassColorPlane';
import { clamp } from './GlassGeometry';
import { GRADIENT_SLIDER_HEIGHT, GlassGradientSlider } from './GlassGradientSlider';
import {
  COLOR_GRID,
  COLOR_GRID_COLUMNS,
  COLOR_GRID_ROWS,
  GlassHsv,
  HUE_GRADIENT,
  SHADE_GRADIENT,
  acrossGradient,
  channelsOf,
  colorGridPlace,
  hsvKept,
  hsvOf,
  hsvToHex,
  parseHex,
} from './GlassHsv';
import { GLASS_METRICS, pillRadius, touchArea } from './GlassMetrics';
import { GlassPlanePoint } from './GlassPlanePoint';
import { GlassPressable } from './GlassPressable';
import { GlassSegmentedControl } from './GlassSegmentedControl';
import { GlassSwatch } from './GlassSwatch';
import { GlassTextField } from './GlassTextField';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing, type } = GLASS_METRICS;

/** The three ways to pick are as high as each other, so nothing under them moves from one to the next. */
const BODY_HEIGHT = GLASS_METRICS.space(50);
const SQUARE_HEIGHT = BODY_HEIGHT - GRADIENT_SLIDER_HEIGHT - spacing.cardGap;
const VALUE_WIDTH = GLASS_METRICS.space(10);
/** How far a cell of the grid reaches under the next, in points. */
const CELL_OVERLAP = 1;
const CHANNEL_HEIGHT = type.label.height + spacing.rowGap + GRADIENT_SLIDER_HEIGHT;
const SWATCH_SIZE = height.pill;
const SWATCHES_IN_ROW = 7;
/** One press of an arrow on the spectrum. */
const SPECTRUM_STEP: GlassPlanePoint = { x: 0.05, y: 0.05 };
const GRID_STEP: GlassPlanePoint = { x: 1 / COLOR_GRID_COLUMNS, y: 1 / COLOR_GRID_ROWS };

/** What the picker calls its parts: the first three on its tabs, the rest to a screen reader too. */
export interface GlassColorPickerLabels {
  grid: string;
  spectrum: string;
  sliders: string;
  hue: string;
  red: string;
  green: string;
  blue: string;
  opacity: string;
  /** The field the colour is typed into as `#RRGGBB`. */
  hex: string;
}

export interface GlassColorPickerViewModel {
  /** The colour, `#RRGGBB`. */
  value: string;
  /** From 0 to 1. Given it, the picker has a slider for it; left out, the colour is opaque. */
  opacity?: number;
  /** Called continuously while the colour changes, with the opacity as well: 1 when the picker has none. */
  onChange: (value: string, opacity: number) => void;
  /** Called once a colour is settled on: the finger lifted, a key was pressed, a colour was tapped or typed. */
  onCommit?: (value: string, opacity: number) => void;
  /** Colours of the app's own under the picker, `#RRGGBB` each, seven to a row. */
  swatches?: readonly string[];
  labels: GlassColorPickerLabels;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassColorPickerState {
  /** Which of the three ways to pick shows. */
  mode: number;
  /** Where on the spectrum the colour is. */
  hsv: GlassHsv;
  /** The text of the field while it is edited; it need not be a colour yet. */
  draft?: string;
}

/** The height of a colour picker with this many swatches, and with or without an opacity slider. */
export function colorPickerHeight(swatchCount = 0, hasOpacity = false): number {
  const rows = Math.ceil(swatchCount / SWATCHES_IN_ROW);
  return (
    height.compact +
    spacing.cardGap +
    BODY_HEIGHT +
    (hasOpacity ? spacing.cardGap + GRADIENT_SLIDER_HEIGHT : 0) +
    spacing.cardGap +
    height.control +
    (rows > 0 ? spacing.cardGap + rows * SWATCH_SIZE + (rows - 1) * spacing.gap : 0)
  );
}

function percent(value: number): string {
  return `${Math.round(value * 100)}%`;
}

/**
 * Picks a colour three ways: from a grid, by hue on a spectrum, or by its red, green and blue. It
 * can be typed as well, and an app can put colours of its own under it. It is flat, for a glass
 * surface, and as wide as its parent; `colorPickerHeight` says how high. `GlassColorWell` opens
 * one from a small button.
 */
export class GlassColorPicker extends StatefulComponent<GlassColorPickerViewModel, GlassColorPickerState> {
  state: GlassColorPickerState = { mode: 0, hsv: { hue: 0, saturation: 0, brightness: 0 } };

  private readonly themeSource = new GlassThemeSource(this);

  onCreate(): void {
    this.state = { ...this.state, hsv: hsvOf(this.viewModel.value) };
  }

  private get opacity(): number {
    return clamp(this.viewModel.opacity ?? 1, 0, 1);
  }

  /** The colour's place on the spectrum: the one last picked, while the colour is still what it gives. */
  private get hsv(): GlassHsv {
    return hsvKept(this.state.hsv, this.viewModel.value);
  }

  private report(value: string, opacity = this.opacity): void {
    if (value !== this.viewModel.value.toUpperCase() || opacity !== this.opacity) {
      this.viewModel.onChange(value, opacity);
    }
  }

  private onCommit = (): void => {
    this.viewModel.onCommit?.(this.viewModel.value, this.opacity);
  };

  private onMode = (mode: number): void => {
    this.setState({ mode });
  };

  private pickHsv(change: Partial<GlassHsv>): void {
    const hsv = { ...this.hsv, ...change };
    this.setState({ hsv });
    this.report(hsvToHex(hsv));
  }

  private onSquare = ({ x, y }: GlassPlanePoint): void => this.pickHsv({ saturation: x, brightness: 1 - y });
  private onHue = (hue: number): void => this.pickHsv({ hue });

  private onCell = ({ x, y }: GlassPlanePoint): void => {
    const row = Math.min(COLOR_GRID_ROWS - 1, Math.floor(y * COLOR_GRID_ROWS));
    const column = Math.min(COLOR_GRID_COLUMNS - 1, Math.floor(x * COLOR_GRID_COLUMNS));
    this.report(COLOR_GRID[row][column]);
  };

  private readonly channelHandlers = [0, 1, 2].map(index => (value: number): void => {
    const channels = channelsOf(this.viewModel.value);
    channels[index] = value;
    this.report(hexOf(channels[0] * 255, channels[1] * 255, channels[2] * 255));
  });

  private onOpacity = (opacity: number): void => this.report(this.viewModel.value.toUpperCase(), Math.round(opacity * 100) / 100);

  private onDraft = (draft: string): void => {
    this.setState({ draft });
    const value = parseHex(draft);
    // Three digits may be the first half of six: they count once the person is done.
    if (value !== undefined && draft.trim().replace('#', '').length === 6) {
      this.report(value);
    }
  };

  private onEditing = (editing: boolean): void => {
    if (editing) {
      this.setState({ draft: this.viewModel.value.toUpperCase() });
      return;
    }
    const value = parseHex(this.state.draft ?? '');
    this.setState({ draft: undefined });
    if (value !== undefined) {
      this.report(value);
      this.onCommit();
    }
  };

  private onSwatch(swatch: string): void {
    // Runs inside the tap animation, so the marks travel.
    this.report(swatch.toUpperCase());
    this.onCommit();
  }

  onRender(): void {
    const { value, opacity, swatches, labels } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const enabled = this.viewModel.enabled !== false;
    const { mode, draft } = this.state;
    <view
      flexDirection="column"
      width="100%"
      height={colorPickerHeight(swatches?.length, opacity !== undefined)}
      opacity={enabled ? 1 : theme.disabledOpacity}
      touchEnabled={enabled}
    >
      <GlassSegmentedControl
        labels={[labels.grid, labels.spectrum, labels.sliders]}
        selectedIndex={mode}
        onChange={this.onMode}
        height={height.compact}
        theme={theme}
      />
      <view key={`body${mode}`} width="100%" height={BODY_HEIGHT} marginTop={spacing.cardGap} flexDirection="column">
        {mode === 0 ? this.renderGrid(theme, enabled) : mode === 1 ? this.renderSpectrum(theme, enabled) : this.renderChannels(theme, enabled)}
      </view>
      {opacity !== undefined ? (
        <layout key="opacity" width="100%" marginTop={spacing.cardGap}>
          <GlassGradientSlider
            value={this.opacity}
            onChange={this.onOpacity}
            onCommit={this.onCommit}
            gradient={acrossGradient(withAlpha(value, 0), withAlpha(value, 1))}
            color={value}
            checkered={true}
            accessibilityLabel={labels.opacity}
            accessibilityValue={percent(this.opacity)}
            enabled={enabled}
            theme={theme}
          />
        </layout>
      ) : undefined}
      <view key="typed" flexDirection="row" alignItems="center" width="100%" height={height.control} marginTop={spacing.cardGap}>
        <GlassSwatch color={value} opacity={this.opacity} size={height.control} borderRadius={radius.inset} theme={theme} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0} marginLeft={spacing.gap}>
          <GlassTextField
            flat={true}
            value={draft ?? value.toUpperCase()}
            onChange={this.onDraft}
            onFocusChange={this.onEditing}
            contentType="noSuggestions"
            returnKeyText="done"
            enabled={enabled}
            accessibilityLabel={labels.hex}
            theme={theme}
          />
        </layout>
      </view>
      {swatches !== undefined && swatches.length > 0 ? this.renderSwatches(swatches, theme, enabled) : undefined}
    </view>;
  }

  private renderGrid(theme: GlassTheme, enabled: boolean): void {
    const { value, labels } = this.viewModel;
    const place = colorGridPlace(value);
    <GlassColorPlane
      point={place && { x: (place.column + 0.5) * GRID_STEP.x, y: (place.row + 0.5) * GRID_STEP.y }}
      onChange={this.onCell}
      onCommit={this.onCommit}
      step={GRID_STEP}
      height={BODY_HEIGHT}
      mark="cell"
      color={value}
      accessibilityLabel={labels.grid}
      accessibilityValue={value}
      enabled={enabled}
      theme={theme}
    >
      <GlassColorGrid />
    </GlassColorPlane>;
  }

  private renderSpectrum(theme: GlassTheme, enabled: boolean): void {
    const { value, labels } = this.viewModel;
    const { hue, saturation, brightness } = this.hsv;
    const pure = hsvToHex({ hue, saturation: 1, brightness: 1 });
    <GlassColorPlane
      point={{ x: saturation, y: 1 - brightness }}
      onChange={this.onSquare}
      onCommit={this.onCommit}
      step={SPECTRUM_STEP}
      height={SQUARE_HEIGHT}
      mark="ring"
      color={value}
      accessibilityLabel={labels.spectrum}
      accessibilityValue={value}
      enabled={enabled}
      theme={theme}
    >
      <view key="hue" position="absolute" left={0} top={0} width="100%" height="100%" background={acrossGradient('#FFFFFF', pure)} />
      <view key="shade" position="absolute" left={0} top={0} width="100%" height="100%" background={SHADE_GRADIENT} />
    </GlassColorPlane>;
    <layout key="hue" width="100%" marginTop={spacing.cardGap}>
      <GlassGradientSlider
        value={hue}
        onChange={this.onHue}
        onCommit={this.onCommit}
        gradient={HUE_GRADIENT}
        color={pure}
        accessibilityLabel={labels.hue}
        accessibilityValue={percent(hue)}
        enabled={enabled}
        theme={theme}
      />
    </layout>;
  }

  private renderChannels(theme: GlassTheme, enabled: boolean): void {
    const { value, labels } = this.viewModel;
    const channels = channelsOf(value);
    [labels.red, labels.green, labels.blue].forEach((label, index) => {
      const at = (channel: number): string => {
        const ends = channels.map((own, place) => (place === index ? channel : own * 255));
        return hexOf(ends[0], ends[1], ends[2]);
      };
      const shown = `${Math.round(channels[index] * 255)}`;
      <layout
        key={`channel${index}`}
        flexDirection="column"
        width="100%"
        height={CHANNEL_HEIGHT}
        marginBottom={index < 2 ? (BODY_HEIGHT - CHANNEL_HEIGHT * 3) / 2 : 0}
      >
        <layout flexDirection="row" height={type.label.height} marginBottom={spacing.rowGap}>
          <label {...type.label} value={label} color={theme.secondaryText} flexGrow={1} flexShrink={1} />
          <label {...type.labelStrong} value={shown} color={theme.primaryText} textAlign="right" width={VALUE_WIDTH} />
        </layout>
        <GlassGradientSlider
          value={channels[index]}
          onChange={this.channelHandlers[index]}
          onCommit={this.onCommit}
          gradient={acrossGradient(at(0), at(255))}
          color={value}
          accessibilityLabel={label}
          accessibilityValue={shown}
          enabled={enabled}
          theme={theme}
        />
      </layout>;
    });
  }

  private renderSwatches(swatches: readonly string[], theme: GlassTheme, enabled: boolean): void {
    const picked = this.viewModel.value.toUpperCase();
    for (let first = 0; first < swatches.length; first += SWATCHES_IN_ROW) {
      <layout
        key={`swatches${first}`}
        flexDirection="row"
        justifyContent="space-between"
        width="100%"
        height={SWATCH_SIZE}
        marginTop={first === 0 ? spacing.cardGap : spacing.gap}
      >
        {Array.from({ length: SWATCHES_IN_ROW }, (_, column) => swatches[first + column]).forEach((swatch, column) => {
          if (swatch === undefined) {
            // Keeps the swatches of a short row under the ones above.
            <layout key={`place${column}`} width={SWATCH_SIZE} />;
            return;
          }
          const selected = swatch.toUpperCase() === picked;
          <GlassPressable
            key={`swatch${column}`}
            width={SWATCH_SIZE}
            height={SWATCH_SIZE}
            borderRadius={pillRadius(SWATCH_SIZE)}
            borderWidth={2}
            borderColor={selected ? theme.primaryText : 'rgba(0,0,0,0)'}
            justifyContent="center"
            alignItems="center"
            {...touchArea(SWATCH_SIZE, SWATCH_SIZE)}
            accessibilityLabel={swatch}
            accessibilityStateSelected={selected}
            accessibilityStateDisabled={enabled ? undefined : true}
            onTap={() => this.onSwatch(swatch)}
          >
            <GlassSwatch color={swatch} size={SWATCH_SIZE - 8} theme={theme} />
          </GlassPressable>;
        })}
      </layout>;
    }
  }
}

/**
 * The cells of the grid. A component of its own with nothing to follow, so they are rendered once.
 * Each reaches a point in under the next ones: cells that only met would show what is behind them
 * along an edge that falls between two pixels.
 */
class GlassColorGrid extends Component {
  onRender(): void {
    COLOR_GRID.forEach((row, index) => {
      <layout key={`row${index}`} flexDirection="row" width="100%" flexGrow={1} flexShrink={1} flexBasis={0}>
        {row.forEach((color, column) => {
          <layout key={`${column}`} height="100%" flexGrow={1} flexShrink={1} flexBasis={0}>
            <view position="absolute" left={0} top={0} right={-CELL_OVERLAP} bottom={-CELL_OVERLAP} backgroundColor={color} />
          </layout>;
        })}
      </layout>;
    });
  }
}
