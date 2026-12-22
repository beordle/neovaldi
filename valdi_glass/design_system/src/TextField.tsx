import { StatefulComponent } from 'valdi_core/src/Component';
import type { TextFieldAutocapitalization, TextFieldContentType } from 'valdi_tsx/src/NativeTemplateElements';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type Props = {
  id: string;
  label: string;
  value: string;
  placeholder?: string;
  hint?: string;
  error?: string;
  clearTitle?: string;
  hideLabel?: boolean;
  inline?: boolean;
  disabled?: boolean;
  dark?: boolean;
  contentType?: TextFieldContentType;
  autocapitalization?: TextFieldAutocapitalization;
  rightActionTitle?: string;
  rightActionDisabled?: boolean;
  onRightAction?(): void;
  onChange(value: string): void;
  onSubmit?(): void;
};

type State = { pressing: 'clear' | 'action' | null };

/** Cross-platform iOS-style text input with clear button, optional inline mode, and right action. */
export class TextField extends StatefulComponent<Props, State> {
  state: State = { pressing: null };

  onRender(): void {
    const {
      id, label, value, placeholder, hint, error, clearTitle, hideLabel, inline, disabled, dark,
      contentType = 'noSuggestions', autocapitalization = 'sentences',
      rightActionTitle, rightActionDisabled, onRightAction, onChange, onSubmit,
    } = this.viewModel;
    const c = themeColors(dark);
    <view gap={inline ? 2 : 7}>
      {!hideLabel && <label value={label} color={c.muted} font={type.detail}
        marginLeft={16} marginTop={inline ? 10 : 0} numberOfLines={0} />}
      <view borderRadius={inline ? 0 : radii.group} borderWidth={!inline && error ? 1 : 0} borderColor={c.danger}
        backgroundColor={inline ? undefined : (disabled ? c.recessed : c.surface)}
        paddingLeft={16} paddingRight={rightActionTitle ? 12 : 8}
        flexDirection="row" alignItems="center" gap={6}>
        <textfield accessibilityId={id} accessibilityLabel={label} value={value} placeholder={placeholder}
          placeholderColor={c.disabled} height={52} flexGrow={1} flexBasis={0} minWidth={0}
          color={c.ink} font={type.body} enabled={!disabled}
          contentType={contentType} autocapitalization={autocapitalization} autocorrection="none"
          onChange={event => onChange(event.text)} onReturn={onSubmit} />
        {!disabled && value.length > 0 && clearTitle && <view accessibilityId={`${id}-clear`} accessibilityLabel={clearTitle}
          accessibilityCategory="button" touchAreaExtension={6}
          onTouchStart={() => this.setState({ pressing: 'clear' })}
          onTouchEnd={() => this.setState({ pressing: null })}
          onTap={() => { triggerHaptic('light'); onChange(''); }}
          opacity={this.state.pressing === 'clear' ? 0.6 : 1}
          width={44} height={44} alignItems="center" justifyContent="center">
          <view width={20} height={20} borderRadius={10} backgroundColor={c.recessed} alignItems="center" justifyContent="center">
            <label value="×" font={type.body} color={c.muted} />
          </view>
        </view>}
        {rightActionTitle && onRightAction && <view accessibilityId={`${id}-action`} accessibilityLabel={rightActionTitle}
          accessibilityCategory="button" accessibilityStateDisabled={rightActionDisabled}
          touchAreaExtension={6}
          onTouchStart={rightActionDisabled ? undefined : () => this.setState({ pressing: 'action' })}
          onTouchEnd={rightActionDisabled ? undefined : () => this.setState({ pressing: null })}
          onTap={rightActionDisabled ? undefined : () => { triggerHaptic('light'); onRightAction(); }}
          minWidth={48} minHeight={44} alignItems="center" justifyContent="center"
          opacity={rightActionDisabled ? 0.45 : this.state.pressing === 'action' ? 0.6 : 1}>
          <label value={rightActionTitle} font={type.detail} color={c.ink} />
        </view>}
      </view>
      {(error || hint) && <label accessibilityId={`${id}-${error ? 'error' : 'hint'}`} value={error ?? hint}
        accessibilityStateLiveRegion={!!error} color={error ? c.danger : c.muted}
        font={type.detail} marginLeft={16} marginRight={16} numberOfLines={0} />}
    </view>;
  }
}
