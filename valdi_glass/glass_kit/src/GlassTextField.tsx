import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont } from 'valdi_core/src/SystemFont';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { EditTextEvent } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial } from './GlassAttributes';
import { withAlpha } from './GlassColor';
import { GlassKeyboardProvider } from './GlassKeyboard';
import { GlassMaterials } from './GlassMaterials';
import { GlassMotion } from './GlassMotion';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const FIELD_HEIGHT = 50;
/** The space kept between a field being edited and the keyboard. */
const KEYBOARD_GAP = 12;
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
  /**
   * While being edited, the capsule leaves its place and floats just above the keyboard if the
   * keyboard would cover it; it returns when editing ends. On unless false. Needs a
   * `GlassKeyboardProvider` around the app.
   */
  avoidsKeyboard?: boolean;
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
 * being composed shows underlined in the field as it is typed. If the keyboard would cover the
 * field, the capsule floats up to sit above it for as long as it is edited.
 */
export class GlassTextField extends StatefulComponent<GlassTextFieldViewModel, GlassTextFieldState> {
  state: GlassTextFieldState = { focused: false };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keyboardTop = new GlassStoreReader<number | undefined>(this, GlassKeyboardProvider);
  /** The capsule's top edge in the app's root while it is in its own place. */
  private restingTop?: number;
  private lift = 0;

  // The touch that starts editing is also what tells the capsule where it is on screen.
  private onTouchStart = (event: TouchEvent): void => {
    this.restingTop = event.absoluteY - event.y + this.lift;
  };

  private liftAbove(keyboardTop: number | undefined): number {
    if (!this.state.focused || this.viewModel.avoidsKeyboard === false) {
      return 0;
    }
    if (keyboardTop === undefined || this.restingTop === undefined) {
      return 0;
    }
    return Math.max(0, this.restingTop + FIELD_HEIGHT + KEYBOARD_GAP - keyboardTop);
  }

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
    this.lift = this.liftAbove(this.keyboardTop.read());
    <LiquidGlass
      {...GlassMaterials.control}
      {...(focused ? FOCUSED_OPTICS : undefined)}
      glassTint={focused ? withAlpha(theme.accent, 0.26) : theme.surfaceTint}
      glassMaterial={glassMaterial}
      width={width ?? '100%'}
      height={FIELD_HEIGHT}
      marginTop={marginTop}
      translationY={-this.lift}
      onTouchStart={this.onTouchStart}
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
