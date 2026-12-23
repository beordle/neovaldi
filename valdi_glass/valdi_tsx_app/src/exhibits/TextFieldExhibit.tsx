import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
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
  secure: boolean;
}

/** An editable text field, typed into with the platform's keyboard and input method, and a clear button that can be undone. */
export class TextFieldExhibit extends Exhibit<TextFieldViewModel, TextFieldState> {
  state: TextFieldState = { inputText: SAMPLE_TEXT, secure: false };

  protected memoryKey(): string {
    return 'textField';
  }

  private onChange = (text: string): void => {
    this.setState({ inputText: text });
  };

  private onToggleSecure = (): void => {
    this.setState({ secure: !this.state.secure });
  };

  private onClear = (): void => {
    const previous = this.state.inputText;
    this.setState({ inputText: '' });
    this.viewModel.showUndoToast('已清空输入框内容', () => this.restoreState({ inputText: previous }));
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const optics = this.opticsSource.resolve();
    <GlassTextField
      value={this.state.inputText}
      secure={this.state.secure}
      placeholder="点击输入 · 支持中文输入法"
      glassMaterial={optics.activeMaterial}
      marginTop={10}
      accessibilityLabel="文本输入"
      onChange={this.onChange}
    >
      <GlassPressable
        height={28}
        paddingLeft={10}
        paddingRight={10}
        marginRight={6}
        borderRadius={14}
        backgroundColor={this.state.secure ? theme.accent : theme.controlFill}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel="密文"
        onTap={this.onToggleSecure}
      >
        <label value="密文" font={systemBoldFont(12)} color={this.state.secure ? theme.onAccent : theme.primaryText} height={16} />
      </GlassPressable>
      <GlassPressable
        width={28}
        height={28}
        borderRadius={14}
        backgroundColor={withAlpha(theme.destructive, 0.24)}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel="清空"
        onTap={this.onClear}
      >
        <GlassIcon name="close" size={16} color={theme.destructive} />
      </GlassPressable>
    </GlassTextField>;
  }
}
