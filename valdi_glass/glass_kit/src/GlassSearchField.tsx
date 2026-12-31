import { Component } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon } from './GlassIcon';
import { GLASS_METRICS, pillRadius, touchArea } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
import { GlassSpinner } from './GlassSpinner';
import { GlassTextField } from './GlassTextField';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, spacing } = GLASS_METRICS;
const ACCESSORY_SIZE = height.pill;
const ICON_SIZE = 16;

export interface GlassSearchFieldViewModel {
  value: string;
  /** Called with the text as it is typed, and with none when it is cleared. */
  onChange: (text: string) => void;
  /** The search key of the keyboard. The field stops editing afterwards. */
  onSubmit?: (text: string) => void;
  onFocusChange?: (focused: boolean) => void;
  placeholder?: string;
  /** What a screen reader calls the button that empties the field. */
  clearLabel: string;
  /** Shows that results are on their way. Defaults to false. */
  busy?: boolean;
  /** Makes the field a recess 44 points high, for one inside a glass surface; see `GlassTextField`. Defaults to false. */
  flat?: boolean;
  /** Whether the glass field floats above a keyboard that would cover it. Defaults to true. */
  avoidsKeyboard?: boolean;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Defaults to `'100%'`. */
  width?: number | string;
  marginTop?: number;
  /** What a screen reader says. Defaults to the placeholder. */
  accessibilityLabel?: string;
}

/**
 * A field to search with: a magnifier before the text, and a button that empties it while there
 * is any. Emptying it leaves the keyboard up, for the next word. What is found is the app's to
 * show; `GlassCommandPalette` is a search with its results.
 */
export class GlassSearchField extends Component<GlassSearchFieldViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private onClear = (): void => this.viewModel.onChange('');

  onRender(): void {
    const { value, onChange, onSubmit, clearLabel, busy, enabled, ...field } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassTextField
      {...field}
      value={value}
      onChange={onChange}
      onReturn={onSubmit}
      enabled={enabled}
      icon="search"
      contentType="noSuggestions"
      returnKeyText="search"
    >
      {busy ? (
        <layout key="busy" marginLeft={spacing.gap}>
          <GlassSpinner size={ICON_SIZE} color={theme.secondaryText} />
        </layout>
      ) : undefined}
      {value.length > 0 && enabled !== false ? (
        <GlassPressable
          key="clear"
          width={ACCESSORY_SIZE}
          height={ACCESSORY_SIZE}
          borderRadius={pillRadius(ACCESSORY_SIZE)}
          marginLeft={spacing.gap}
          {...touchArea(ACCESSORY_SIZE, ACCESSORY_SIZE)}
          backgroundColor={theme.controlFill}
          justifyContent="center"
          alignItems="center"
          accessibilityLabel={clearLabel}
          onTap={this.onClear}
        >
          <GlassIcon name="close" size={ICON_SIZE} color={theme.primaryText} />
        </GlassPressable>
      ) : undefined}
    </GlassTextField>;
  }
}
