import { EditTextEvent, TextViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GLASS_CONTROL_SIZES, pillRadius } from './GlassMetrics';
import { LiquidGlass } from './GlassSurface';
import { EditingComponent, EditingViewModel, textAreaLayout } from './GlassTextEditing';

const { height: FIELD_HEIGHT, paddingLeading, paddingTrailing } = GLASS_CONTROL_SIZES.textField;
const DEFAULT_MIN_LINES = 3;
const DEFAULT_MAX_LINES = 8;

export interface GlassTextAreaViewModel extends EditingViewModel {
  /** The area is never less high than this many lines. Defaults to 3. */
  minLines?: number;
  /** With more lines than this the text scrolls. Defaults to 8. */
  maxLines?: number;
  /**
   * Makes the return key end editing, as in a `GlassTextField`, where it otherwise types a
   * newline: for a message that return sends. Pasted text keeps its newlines. Defaults to false.
   */
  closesOnReturn?: boolean;
  /** The return key, whether it ends editing or types a newline; `text` is the text before that newline. */
  onReturn?: (text: string) => void;
}

/**
 * A field for text of several lines, on glass. It is as high as its text, between `minLines`
 * and `maxLines`; more text than that scrolls to keep the caret in sight, and shows its start
 * again when editing ends. The return key types a newline unless `closesOnReturn`. With one line
 * it is as high as a `GlassTextField`, and it takes focus, stays clear of the keyboard and ends
 * editing as one does.
 */
export class GlassTextArea extends EditingComponent<GlassTextAreaViewModel, TextViewInteractive> {
  private onReturn = (event: EditTextEvent): void => this.viewModel.onReturn?.(event.text);

  onRender(): void {
    const { minLines, maxLines, closesOnReturn } = this.viewModel;
    const theme = this.resolveTheme();
    const layout = textAreaLayout(minLines ?? DEFAULT_MIN_LINES, maxLines ?? DEFAULT_MAX_LINES);
    <LiquidGlass
      {...this.surfaceAttributes(theme, layout.inset)}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      flexDirection="row"
      alignItems="flex-start"
      paddingLeft={paddingLeading}
      paddingRight={paddingTrailing}
    >
      <textview
        ref={this.input}
        {...this.textAttributes(theme)}
        lineHeightAbsolute={layout.lineHeight}
        textGravity="top"
        closesWhenReturnKeyPressed={closesOnReturn === true}
        minHeight={layout.minTextHeight}
        maxHeight={layout.maxTextHeight}
        marginTop={layout.inset}
        marginBottom={layout.inset}
        // A tap on the glass above or below the text is meant for it too.
        touchAreaExtensionTop={layout.inset}
        touchAreaExtensionBottom={layout.inset}
        onReturn={this.onReturn}
      />
      {/* Beside the last line, as they are beside the only one of a GlassTextField. */}
      <layout height={FIELD_HEIGHT} flexDirection="row" alignItems="center" alignSelf="flex-end">
        <slot />
      </layout>
    </LiquidGlass>;
  }
}
