import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassTextField } from 'glass_kit/src/GlassTextField';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { height, spacing } = GLASS_METRICS;

const SAMPLE_TEXT = 'Valdi Glass 26';

export interface TextFieldViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface TextFieldState {
  inputText: string;
  secure: boolean;
}

/** An editable text field, typed into with the platform's keyboard and input method, and a clear button that can be undone. */
export class TextFieldExhibit extends Exhibit<TextFieldViewModel, TextFieldState> {
  state: TextFieldState = { inputText: SAMPLE_TEXT, secure: false };

  private clearedText = '';

  protected memoryKey(): string {
    return 'textField';
  }

  private onChange = (text: string): void => {
    this.setState({ inputText: text });
  };

  private onToggleSecure = (): void => {
    this.setState({ secure: !this.state.secure });
  };

  /** Puts the cleared text back, before whatever was typed since. */
  private onUndoClear = (): void => {
    this.restoreState({ inputText: this.clearedText + this.state.inputText });
    this.clearedText = '';
  };

  private onClear = (): void => {
    // Tapped again on an empty field, it is still the text cleared last that undo brings back.
    this.clearedText = this.state.inputText || this.clearedText;
    this.setState({ inputText: '' });
    this.viewModel.showUndoToast('已清空输入框内容', this.onUndoClear);
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const optics = this.opticsSource.resolve();
    <GlassTextField
      value={this.state.inputText}
      secure={this.state.secure}
      placeholder="点击输入 · 支持中文输入法"
      glassMaterial={optics.activeMaterial}
      marginTop={spacing.cardGap}
      accessibilityLabel="文本输入"
      onChange={this.onChange}
    >
      <GlassPillButton
        label="密文"
        role={this.state.secure ? 'accent' : 'normal'}
        accessibilityStateSelected={this.state.secure}
        marginRight={spacing.rowGap}
        onTap={this.onToggleSecure}
      />
      <GlassPressable
        width={height.pill}
        height={height.pill}
        borderRadius={pillRadius(height.pill)}
        backgroundColor={theme.platterFill}
        {...touchArea(height.pill, height.pill)}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel="清空"
        onTap={this.onClear}
      >
        <GlassIcon name="close" size={16} color={theme.destructiveText} />
      </GlassPressable>
    </GlassTextField>;
  }
}
