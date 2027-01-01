import { GlassColorWell } from 'glass_kit/src/GlassColorWell';
import { GLASS_METRICS, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { COLOR_PICKER_LABELS } from '../gallery/PickerLabels';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

const THEME_DOT_NAME = '主题色';
/** Diameter of a dot with its selection ring, where the row has room for it. */
const DOT_SIZE = 40;
const SWATCH_HEXES = SWATCH_COLORS.map(({ hex }) => hex);

interface ColorPickerState {
  /** The colour in the well while it is still changing: the whole theme is made anew once it is settled on. */
  draft?: string;
}

/**
 * Row of accent colours; the selected one sits in a ring. The first dot is the theme's own
 * accent and is selected until a swatch is picked; the well at the end picks any other. The selection is the swatch store's, which
 * the gallery root turns into the accent of the theme everything draws with.
 */
export class ColorPickerExhibit extends StatefulComponent<{}, ColorPickerState> {
  state: ColorPickerState = {};

  private readonly themeSource = new GlassThemeSource(this);
  private readonly swatchSource = new SwatchSource(this);

  private readonly themeHandler = (): void => this.swatchSource.store?.set(undefined);
  private readonly swatchHandlers = SWATCH_COLORS.map(({ hex }) => () => this.swatchSource.store?.set(hex));
  private readonly onDraft = (draft: string): void => this.setState({ draft });
  private readonly onCustom = (hex: string): void => {
    this.setState({ draft: undefined });
    this.swatchSource.store?.set(hex);
  };

  private renderDot(name: string, color: string, selected: boolean, ringColor: string, onTap: () => void): void {
    // A dot is as large as the row lets it be, up to its full size: seven share a narrow screen.
    <GlassPressable
      flexShrink={1}
      flexBasis={DOT_SIZE}
      maxWidth={DOT_SIZE}
      aspectRatio={1}
      borderRadius={DOT_SIZE / 2}
      {...touchArea(DOT_SIZE, DOT_SIZE)}
      backgroundColor={selected ? ringColor : 'rgba(0,0,0,0)'}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel={name}
      accessibilityStateSelected={selected}
      onTap={onTap}
    >
      <view width={selected ? '80%' : '85%'} height={selected ? '80%' : '85%'} borderRadius={DOT_SIZE / 2} backgroundColor={color} />
    </GlassPressable>;
  }

  onRender(): void {
    const picked = this.swatchSource.resolve();
    const { isLight, primaryText, accent, accentText } = this.themeSource.resolve();
    // Outside the gallery root there is no store, and the theme's accent is its own.
    const ownTheme = this.swatchSource.store?.ownTheme;
    const themeAccent = ownTheme === undefined ? accent : (isLight ? ownTheme.light : ownTheme.dark).accent;
    const name = picked === undefined ? THEME_DOT_NAME : SWATCH_COLORS.find(({ hex }) => hex === picked)?.name ?? picked;
    <ExhibitCard
      material="row"
      width="100%"
      marginBottom={spacing.gap}
      flexDirection="column"
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={10}>
        <label {...type.title} value="ColorPicker · 液态调色盘" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <label {...type.title} value={name} textAlign="right" color={accentText} width={80} />
      </view>
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={DOT_SIZE}>
        {this.renderDot(THEME_DOT_NAME, themeAccent, picked === undefined, primaryText, this.themeHandler)}
        {SWATCH_COLORS.forEach((sw, si) => {
          this.renderDot(sw.name, sw.hex, picked === sw.hex, primaryText, this.swatchHandlers[si]);
        })}
        <GlassColorWell
          value={this.state.draft ?? picked ?? themeAccent}
          onChange={this.onDraft}
          onCommit={this.onCustom}
          swatches={SWATCH_HEXES}
          labels={COLOR_PICKER_LABELS}
          accessibilityLabel="自选颜色"
        />
      </view>
    </ExhibitCard>;
  }
}
