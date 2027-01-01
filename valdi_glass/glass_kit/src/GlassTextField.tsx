import {
  EditTextEvent,
  TextFieldContentType,
  TextFieldInteractive,
  TextFieldReturnKeyText,
} from 'valdi_tsx/src/NativeTemplateElements';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassPlatter } from './GlassPlatter';
import { LiquidGlass } from './GlassSurface';
import { EditingComponent, EditingViewModel } from './GlassTextEditing';
import { GlassTheme } from './GlassTheme';

const { height: FIELD_HEIGHT, paddingLeading, paddingTrailing } = GLASS_CONTROL_SIZES.textField;
/** In a glass surface the field is a control among others, and as high as they are. */
const FLAT_HEIGHT = GLASS_METRICS.height.control;
const ICON_SIZE = 18;

export interface GlassTextFieldViewModel extends EditingViewModel {
  /** The return key. The field stops editing afterwards. */
  onReturn?: (text: string) => void;
  /** Shows a bullet for each character, as a password field does. */
  secure?: boolean;
  /** What the text is, which picks the on-screen keyboard: digits, an address. Not used while `secure`. */
  contentType?: TextFieldContentType;
  /** What the return key of the on-screen keyboard says. */
  returnKeyText?: TextFieldReturnKeyText;
  /** Drawn before the text. */
  icon?: GlassIconName;
  /**
   * Makes the field a recess, for one inside a glass surface: glass does not show on glass. A
   * recess is 44 points high, and stays in its place when the keyboard comes, since what it is
   * cut into would not go with it. It is not to change while the field is there. Defaults to
   * false.
   */
  flat?: boolean;
}

/**
 * A single-line text field in a glass capsule, or in a recess of one (`flat`). A tap on the text starts editing with the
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
    if (this.viewModel.flat) {
      <GlassPlatter
        key="recess"
        {...this.recessAttributes(theme)}
        height={FLAT_HEIGHT}
        borderRadius={pillRadius(FLAT_HEIGHT)}
        flexDirection="row"
        alignItems="center"
        paddingLeft={GLASS_METRICS.spacing.tilePadding}
        paddingRight={GLASS_METRICS.spacing.gap}
      >
        {this.renderText(theme, FLAT_HEIGHT)}
        <slot />
      </GlassPlatter>;
      return;
    }
    <LiquidGlass
      key="glass"
      {...this.surfaceAttributes(theme, 0)}
      height={FIELD_HEIGHT}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      flexDirection="row"
      alignItems="center"
      paddingLeft={paddingLeading}
      paddingRight={paddingTrailing}
    >
      {this.renderText(theme, FIELD_HEIGHT)}
      <slot />
    </LiquidGlass>;
  }

  private renderText(theme: GlassTheme, height: number): void {
    const { icon, enabled } = this.viewModel;
    if (icon !== undefined) {
      <GlassIcon
        key="icon"
        name={icon}
        size={ICON_SIZE}
        color={theme.secondaryText}
        opacity={enabled === false ? theme.disabledOpacity : undefined}
        marginRight={GLASS_METRICS.spacing.gap}
      />;
    }
    <textfield
      key="text"
      ref={this.input}
      {...this.textAttributes(theme)}
      contentType={this.viewModel.secure ? 'password' : this.viewModel.contentType ?? 'default'}
      returnKeyText={this.viewModel.returnKeyText}
      height={height}
      onReturn={this.onReturn}
    />;
  }
}
