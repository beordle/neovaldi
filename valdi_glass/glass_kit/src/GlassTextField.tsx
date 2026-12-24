import {
  EditTextEvent,
  TextFieldContentType,
  TextFieldInteractive,
  TextFieldReturnKeyText,
} from 'valdi_tsx/src/NativeTemplateElements';
import { GLASS_CONTROL_SIZES, pillRadius } from './GlassMetrics';
import { LiquidGlass } from './GlassSurface';
import { EditingComponent, EditingViewModel } from './GlassTextEditing';

const { height: FIELD_HEIGHT, paddingLeading, paddingTrailing } = GLASS_CONTROL_SIZES.textField;

export interface GlassTextFieldViewModel extends EditingViewModel {
  /** The return key. The field stops editing afterwards. */
  onReturn?: (text: string) => void;
  /** Shows a bullet for each character, as a password field does. */
  secure?: boolean;
  /** What the text is, which picks the on-screen keyboard: digits, an address. Not used while `secure`. */
  contentType?: TextFieldContentType;
  /** What the return key of the on-screen keyboard says. */
  returnKeyText?: TextFieldReturnKeyText;
}

/**
 * A single-line text field in a glass capsule. A tap on the text starts editing with the
 * platform's keyboard and input method: the caret goes where the text is tapped, and text still
 * being composed shows underlined in the field as it is typed. Text wider than the field scrolls
 * to keep the caret in sight, and shows its start again when editing ends. If the keyboard would
 * cover the field, the capsule floats up to sit above it for as long as it is edited. Editing
 * ends when the part of the screen the field is in goes away, as a pager's page does when
 * another is shown: the keyboard does not stay up over a field nobody sees.
 */
export class GlassTextField extends EditingComponent<GlassTextFieldViewModel, TextFieldInteractive> {
  private onReturn = (event: EditTextEvent): void => this.viewModel.onReturn?.(event.text);

  onRender(): void {
    const theme = this.resolveTheme();
    <LiquidGlass
      {...this.surfaceAttributes(theme, 0)}
      height={FIELD_HEIGHT}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      flexDirection="row"
      alignItems="center"
      paddingLeft={paddingLeading}
      paddingRight={paddingTrailing}
    >
      <textfield
        ref={this.input}
        {...this.textAttributes(theme)}
        contentType={this.viewModel.secure ? 'password' : this.viewModel.contentType ?? 'default'}
        returnKeyText={this.viewModel.returnKeyText}
        height={FIELD_HEIGHT}
        onReturn={this.onReturn}
      />
      <slot />
    </LiquidGlass>;
  }
}
