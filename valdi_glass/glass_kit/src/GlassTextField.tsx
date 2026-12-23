import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial } from './GlassAttributes';
import { GlassKeyboard, GlassKeyboardProvider } from './GlassKeyboard';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassStoreReader, watchPartAway } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height: FIELD_HEIGHT, paddingLeading, paddingTrailing } = GLASS_CONTROL_SIZES.textField;
/** The space kept between a field being edited and the keyboard. */
const KEYBOARD_GAP = GLASS_METRICS.space(3);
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
  /** False shows the text, at the theme's `disabledOpacity`, without letting it be edited. Defaults to true. */
  enabled?: boolean;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  width?: number | string;
  marginTop?: number;
  /** What a screen reader says. Defaults to the placeholder. */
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
 * field, the capsule floats up to sit above it for as long as it is edited. Editing ends when
 * the part of the screen the field is in goes away, as a pager's page does when another is
 * shown: the keyboard does not stay up over a field nobody sees.
 */
export class GlassTextField extends StatefulComponent<GlassTextFieldViewModel, GlassTextFieldState> {
  state: GlassTextFieldState = { focused: false };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keyboard = new GlassStoreReader<GlassKeyboard | undefined>(this, GlassKeyboardProvider);

  /** How far the capsule rises so that the keyboard does not cover it. */
  private liftAbove(keyboard: GlassKeyboard | undefined): number {
    if (keyboard === undefined || !this.state.focused || this.viewModel.avoidsKeyboard === false) {
      return 0;
    }
    return Math.max(0, keyboard.fieldBottom + KEYBOARD_GAP - keyboard.top);
  }

  private setFocused(focused: boolean): void {
    this.animate(focused ? GlassMotion.select : GlassMotion.release, () => {
      this.setState({ focused });
    });
    this.viewModel.onFocusChange?.(focused);
  }

  private readonly input = new ElementRef<TextFieldInteractive>();
  /** Whether the field has asked to be told when its part of the screen goes away. */
  private watchesPartAway = false;
  /** Whether the element has been told to stop editing and has not yet reported the end. */
  private ending = false;

  private onEditBegin = (): void => {
    if (!this.watchesPartAway) {
      // Asked for at the first edit: a field that is never edited has nothing to end.
      this.watchesPartAway = true;
      watchPartAway(this, this.endEditing);
    }
    this.setFocused(true);
  };

  /**
   * Ends the editing from here, where the person did not: the element is told that it is not
   * focused, and reports the end as it does any other, which is when the capsule and the owner
   * hear of it.
   *
   * The element keeps its own focus, so it is given a value for it only here, and only until it
   * reports the end. Echoing its focus back to it as it changes could arrive after the person
   * had moved on to another field, and take the focus back.
   */
  private endEditing = (): void => {
    if (this.state.focused && !this.ending && !this.isDestroyed()) {
      this.ending = true;
      this.input.single()?.setAttribute('focused', false);
    }
  };

  private onEditEnd = (): void => {
    if (this.ending) {
      this.ending = false;
      // Taken back, so that the same value ends an edit the next time. The element is not
      // being edited now, and to one that is not, no value and false are the same.
      this.input.single()?.setAttribute('focused', undefined);
    }
    this.setFocused(false);
  };
  private onChange = (event: EditTextEvent): void => this.viewModel.onChange(event.text);
  private onReturn = (event: EditTextEvent): void => this.viewModel.onReturn?.(event.text);

  onRender(): void {
    const { value, placeholder, secure, enabled, glassMaterial, width, marginTop, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { focused } = this.state;
    const lift = this.liftAbove(this.keyboard.read());
    <LiquidGlass
      {...GlassMaterials.control}
      {...(focused ? FOCUSED_OPTICS : undefined)}
      glassTint={focused ? theme.focusTint : theme.surfaceTint}
      glassMaterial={glassMaterial}
      width={width ?? '100%'}
      height={FIELD_HEIGHT}
      marginTop={marginTop}
      translationY={-lift}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      flexDirection="row"
      alignItems="center"
      paddingLeft={paddingLeading}
      paddingRight={paddingTrailing}
    >
      <textfield
        ref={this.input}
        value={value}
        placeholder={placeholder}
        placeholderColor={theme.secondaryText}
        contentType={secure ? 'password' : 'default'}
        tintColor={theme.accent}
        enabled={enabled}
        opacity={enabled === false ? theme.disabledOpacity : undefined}
        accessibilityStateDisabled={enabled === false ? true : undefined}
        font={GLASS_METRICS.type.input.font}
        color={theme.primaryText}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={FIELD_HEIGHT}
        accessibilityLabel={accessibilityLabel ?? placeholder}
        onChange={this.onChange}
        onReturn={this.onReturn}
        onEditBegin={this.onEditBegin}
        onEditEnd={this.onEditEnd}
      />
      <slot />
    </LiquidGlass>;
  }
}
