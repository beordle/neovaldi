import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassTextField } from 'glass_kit/src/GlassTextField';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const SAMPLE_TEXT = 'Valdi Glass 26';

export interface TextFieldViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface TextFieldState {
  inputText: string;
}

/** An editable text field, typed into with the platform's keyboard and input method, and a clear button that can be undone. */
export class TextFieldExhibit extends Exhibit<TextFieldViewModel, TextFieldState> {
  state: TextFieldState = { inputText: SAMPLE_TEXT };

  protected memoryKey(): string {
    return 'textField';
  }

  private onChange = (text: string): void => {
    this.setState({ inputText: text });
  };

  private onClear = (): void => {
    const previous = this.state.inputText;
    this.setState({ inputText: '' });
    this.viewModel.showUndoToast('已清空输入框内容', () => this.restoreState({ inputText: previous }));
  };

  onRender(): void {
    <GlassTextField
      value={this.state.inputText}
      placeholder="点击输入 · 支持中文输入法"
      glassMaterial={this.viewModel.t.activeMaterial}
      marginTop={10}
      accessibilityLabel="文本输入"
      onChange={this.onChange}
    >
      <GlassPressable
        width={28}
        height={28}
        borderRadius={14}
        backgroundColor="rgba(255,59,48,0.24)"
        justifyContent="center"
        alignItems="center"
        accessibilityLabel="清空"
        onTap={this.onClear}
      >
        <label value="×" font={systemBoldFont(15)} textAlign="center" color="#FFFFFF" width={20} height={18} />
      </GlassPressable>
    </GlassTextField>;
  }
}
