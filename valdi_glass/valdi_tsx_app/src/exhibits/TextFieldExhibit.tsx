import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const SAMPLE_TEXT = 'Valdi Glass 26';

export interface TextFieldViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface TextFieldState {
  inputFocused: boolean;
  inputSecure: boolean;
  inputText: string;
}

/** Text field pill with a secure-entry toggle and a clear button that can be undone. */
export class TextFieldExhibit extends Exhibit<TextFieldViewModel, TextFieldState> {
  state: TextFieldState = { inputFocused: false, inputSecure: false, inputText: SAMPLE_TEXT };

  protected memoryKey(): string {
    return 'textField';
  }

  private onToggleFocus = (): void => {
    this.setState({ inputFocused: !this.state.inputFocused, inputText: this.state.inputText || SAMPLE_TEXT });
  };

  private onToggleSecure = (): void => {
    this.setState({ inputSecure: !this.state.inputSecure });
  };

  private onClear = (): void => {
    const previous = this.state.inputText;
    this.animateSpring({ inputText: '', inputFocused: false });
    this.viewModel.showUndoToast('已清空输入框内容', () => this.restoreState({ inputText: previous }));
  };

  onRender(): void {
    const s = this.state;
    const { isLight, primaryText, subText, cardTint, activeMatFlags, cardBlur } = this.viewModel.t;
    <LiquidGlass
      width="100%"
      height={50}
      marginTop={10}
      borderRadius={25}
      glassBlurRadius={cardBlur}
      glassTint={s.inputFocused ? 'rgba(10,132,255,0.26)' : cardTint}
      bevelWidth={s.inputFocused ? 16 : 12}
      refractStrength={s.inputFocused ? 18 : 12}
      rimIntensity={s.inputFocused ? 1.45 : 0.95}
      edrSpecularGain={s.inputFocused ? 2.1 : 1.4}
      materialFlags={activeMatFlags}
      flexDirection="row"
      alignItems="center"
      paddingLeft={14}
      paddingRight={10}
      onTap={this.onToggleFocus}
    >
      <label value={s.inputSecure ? '🔒' : '✎'} font={systemBoldFont(14)} color={s.inputFocused ? '#0A84FF' : subText} width={22} height={18} marginRight={6} />
      <label
        value={s.inputText ? (s.inputSecure ? '••••••••••••' : s.inputText) : '点击输入 · TextField / SecureField'}
        font={s.inputText ? systemBoldFont(13) : systemFont(12)}
        color={s.inputText ? primaryText : subText}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={18}
      />
      <GlassPressable
        width={42}
        height={28}
        borderRadius={14}
        backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)'}
        justifyContent="center"
        alignItems="center"
        marginRight={6}
        onTap={this.onToggleSecure}
      >
        <label value={s.inputSecure ? '明文' : '密文'} font={systemBoldFont(10)} textAlign="center" color={primaryText} width={36} height={14} />
      </GlassPressable>
      <GlassPressable
        width={28}
        height={28}
        borderRadius={14}
        backgroundColor="rgba(255,59,48,0.24)"
        justifyContent="center"
        alignItems="center"
        onTap={this.onClear}
      >
        <label value="×" font={systemBoldFont(15)} textAlign="center" color="#FFFFFF" width={20} height={18} />
      </GlassPressable>
    </LiquidGlass>;
  }
}
