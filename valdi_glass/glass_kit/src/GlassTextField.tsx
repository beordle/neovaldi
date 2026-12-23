import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont } from 'valdi_core/src/SystemFont';
import { EditTextEvent } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial } from './GlassAttributes';
import { withAlpha } from './GlassColor';
import { GlassMaterials } from './GlassMaterials';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const FIELD_HEIGHT = 50;
/** The edge of the capsule swells and brightens while the field is being edited. */
const FOCUSED_OPTICS = { bevelWidth: 16, refractStrength: 18, rimIntensity: 1.45, edrSpecularGain: 2.1 };

export interface GlassTextFieldViewModel {
  value: string;
  onChange: (text: string) => void;
  /** The return key. The field stops editing afterwards. */
  onReturn?: (text: string) => void;
  onFocusChange?: (focused: boolean) => void;
  placeholder?: string;
  /** Shows a bullet for each character, as a password field does. */
  secure?: boolean;
  /** False shows the text without letting it be edited. */
  enabled?: boolean;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  width?: number | string;
  marginTop?: number;
  accessibilityLabel?: string;
  /** Accessories shown after the text, such as a clear button. */
  children?: unknown;
}

interface GlassTextFieldState {
  focused: boolean;
}

/**
 * A single-line text field in a glass capsule. A tap on the text starts editing with the
 * platform's keyboard and input method: the caret goes where the text is tapped, and text still
 * being composed shows underlined in the field as it is typed.
 */
export class GlassTextField extends StatefulComponent<GlassTextFieldViewModel, GlassTextFieldState> {
  state: GlassTextFieldState = { focused: false };

  private readonly themeSource = new GlassThemeSource(this);

  private setFocused(focused: boolean): void {
    this.animate(focused ? GlassMotion.select : GlassMotion.release, () => {
      this.setState({ focused });
    });
    this.viewModel.onFocusChange?.(focused);
  }

  private onEditBegin = (): void => this.setFocused(true);
  private onEditEnd = (): void => this.setFocused(false);
  private onChange = (event: EditTextEvent): void => this.viewModel.onChange(event.text);
  private onReturn = (event: EditTextEvent): void => this.viewModel.onReturn?.(event.text);

  onRender(): void {
    const { value, placeholder, secure, enabled, glassMaterial, width, marginTop, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { focused } = this.state;
    <LiquidGlass
      {...GlassMaterials.control}
      {...(focused ? FOCUSED_OPTICS : undefined)}
      glassTint={focused ? withAlpha(theme.accent, 0.26) : theme.surfaceTint}
      glassMaterial={glassMaterial}
      width={width ?? '100%'}
      height={FIELD_HEIGHT}
      marginTop={marginTop}
      borderRadius={FIELD_HEIGHT / 2}
      flexDirection="row"
      alignItems="center"
      paddingLeft={18}
      paddingRight={10}
    >
      <textfield
        value={value}
        placeholder={placeholder}
        placeholderColor={theme.secondaryText}
        contentType={secure ? 'password' : 'default'}
        tintColor={theme.accent}
        enabled={enabled}
        font={systemFont(15)}
        color={theme.primaryText}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={FIELD_HEIGHT}
        accessibilityLabel={accessibilityLabel}
        onChange={this.onChange}
        onReturn={this.onReturn}
        onEditBegin={this.onEditBegin}
        onEditEnd={this.onEditEnd}
      />
      <slot />
    </LiquidGlass>;
  }
}
