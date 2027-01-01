import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { EditTextEvent, TextFieldInteractive, TextViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial } from './GlassAttributes';
import { GlassKeyboard, GlassKeyboardProvider, KEYBOARD_GAP } from './GlassKeyboard';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassStoreReader, watchPartAway } from './GlassStore';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** The edge of the glass swells and brightens while the field is being edited. */
const FOCUSED_OPTICS = { bevelWidth: 16, refractStrength: 18, rimIntensity: 1.45, edrSpecularGain: 2.1 };

/** What `GlassTextField` and `GlassTextArea` have in common. */
export interface EditingViewModel {
  value: string;
  onChange: (text: string) => void;
  onFocusChange?: (focused: boolean) => void;
  placeholder?: string;
  /**
   * While being edited, the glass leaves its place and floats just above the keyboard if the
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

export interface EditingState {
  focused: boolean;
}

/**
 * How far glass that reaches `below` points past the bottom of its text element rises, so that
 * the keyboard does not cover it.
 */
export function liftAbove(keyboard: GlassKeyboard | undefined, below: number): number {
  return keyboard === undefined ? 0 : Math.max(0, keyboard.fieldBottom + below + KEYBOARD_GAP - keyboard.top);
}

/** How a text area is laid out: its text between a least and a most number of lines, and the space around it. */
export interface TextAreaLayout {
  lineHeight: number;
  minTextHeight: number;
  maxTextHeight: number;
  /** Above and below the text. With one line, the glass is as high as a `GlassTextField`. */
  inset: number;
}

/** The layout for `minLines` to `maxLines`: whole lines, at least one, and never fewer at most than at least. */
export function textAreaLayout(minLines: number, maxLines: number): TextAreaLayout {
  const lineHeight = GLASS_METRICS.type.input.height;
  const least = Math.max(1, Math.round(minLines));
  const most = Math.max(least, Math.round(maxLines));
  return {
    lineHeight,
    minTextHeight: least * lineHeight,
    maxTextHeight: most * lineHeight,
    inset: (GLASS_CONTROL_SIZES.textField.height - lineHeight) / 2,
  };
}

/**
 * Base for the glass controls text is typed into. It owns what editing is, whatever the control
 * looks like: the focus and how it shows, staying clear of the keyboard, and ending when the
 * part of the screen the control is in goes away. A subclass renders a surface with
 * `surfaceAttributes` around a text element with `ref={this.input}` and `textAttributes`.
 */
export abstract class EditingComponent<
  ViewModel extends EditingViewModel,
  Element extends TextFieldInteractive | TextViewInteractive,
> extends StatefulComponent<ViewModel, EditingState> {
  state: EditingState = { focused: false };

  protected readonly input = new ElementRef<Element>();
  private readonly themeSource = new GlassThemeSource(this);
  private readonly keyboard = new GlassStoreReader<GlassKeyboard | undefined>(this, GlassKeyboardProvider);
  /** Whether the control has asked to be told when its part of the screen goes away. */
  private watchesPartAway = false;
  /** Whether the element has been told to stop editing and has not yet reported the end. */
  private ending = false;

  protected resolveTheme(): GlassTheme {
    return this.themeSource.resolve(this.viewModel.theme);
  }

  /** The attributes of the glass, which reaches `below` points past the bottom of the text element. */
  protected surfaceAttributes(theme: GlassTheme, below: number) {
    const { glassMaterial, width, marginTop, avoidsKeyboard } = this.viewModel;
    const { focused } = this.state;
    // Read also while it has no use, which is what renders the control again when the keyboard comes.
    const keyboard = this.keyboard.read();
    return {
      ...GlassMaterials.control,
      ...(focused ? FOCUSED_OPTICS : undefined),
      glassTint: focused ? theme.focusTint : theme.surfaceTint,
      glassMaterial,
      width: width ?? '100%',
      marginTop,
      translationY: -(focused && avoidsKeyboard !== false ? liftAbove(keyboard, below) : 0),
    };
  }

  /** The attributes of a recess in place of the glass, for a control inside another glass surface. */
  protected recessAttributes(theme: GlassTheme) {
    const { width, marginTop } = this.viewModel;
    return {
      width: width ?? '100%',
      marginTop,
      fillColor: this.state.focused ? theme.platterPressedFill : theme.platterFill,
    };
  }

  /** The attributes of the text element that don't depend on how many lines it has. */
  protected textAttributes(theme: GlassTheme) {
    const { value, placeholder, enabled, accessibilityLabel } = this.viewModel;
    return {
      value,
      placeholder,
      placeholderColor: theme.secondaryText,
      tintColor: theme.accent,
      enabled,
      opacity: enabled === false ? theme.disabledOpacity : undefined,
      accessibilityStateDisabled: enabled === false ? true : undefined,
      font: GLASS_METRICS.type.input.font,
      color: theme.primaryText,
      flexGrow: 1,
      flexShrink: 1,
      flexBasis: 0,
      accessibilityLabel: accessibilityLabel ?? placeholder,
      onChange: this.onChange,
      onEditBegin: this.onEditBegin,
      onEditEnd: this.onEditEnd,
    };
  }

  private setFocused(focused: boolean): void {
    this.animate(focused ? GlassMotion.select : GlassMotion.release, () => {
      this.setState({ focused });
    });
    this.viewModel.onFocusChange?.(focused);
  }

  private tellFocused(focused: boolean | undefined): void {
    // Every element this can be has the attribute, which the type of one that is a parameter doesn't show.
    this.input.single()?.setAttribute('focused' as Extract<keyof Element, string>, focused as Element['focused'] as any);
  }

  private onEditBegin = (): void => {
    if (!this.watchesPartAway) {
      // Asked for at the first edit: a control that is never edited has nothing to end.
      this.watchesPartAway = true;
      watchPartAway(this, this.endEditing);
    }
    this.setFocused(true);
  };

  /**
   * Ends the editing from here, where the person did not: the element is told that it is not
   * focused, and reports the end as it does any other, which is when the glass and the owner
   * hear of it.
   *
   * The element keeps its own focus, so it is given a value for it only here, and only until it
   * reports the end. Echoing its focus back to it as it changes could arrive after the person
   * had moved on to another field, and take the focus back.
   */
  private endEditing = (): void => {
    if (this.state.focused && !this.ending) {
      this.ending = true;
      this.tellFocused(false);
    }
  };

  private onEditEnd = (): void => {
    if (this.ending) {
      this.ending = false;
      // Taken back, so that the same value ends an edit the next time. The element is not
      // being edited now, and to one that is not, no value and false are the same.
      this.tellFocused(undefined);
    }
    this.setFocused(false);
  };

  private onChange = (event: EditTextEvent): void => this.viewModel.onChange(event.text);
}
