import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { Device } from 'valdi_core/src/Device';
import { Button } from './Button';
import { radii, themeColors, type } from './tokens';

type Props = {
  id: string;
  title: string;
  message: string;
  cancelTitle: string;
  confirmTitle: string;
  destructive?: boolean;
  disabled?: boolean;
  dark?: boolean;
  onCancel(): void;
  onConfirm(): void;
};

type State = { entered: boolean };

/** Cross-platform iOS-style modal confirmation dialog with Liquid Glass surface and entrance animation. */
export class ConfirmDialog extends StatefulComponent<Props, State> {
  state: State = { entered: false };

  onCreate(): void {
    setTimeout(() => {
      if (this.isDestroyed()) return;
      this.animate({ duration: 0.22, curve: AnimationCurve.EaseOut }, () => {
        this.setState({ entered: true });
      });
    }, 16);
  }

  onRender(): void {
    const { id, title, message, cancelTitle, confirmTitle, destructive, disabled, dark, onCancel, onConfirm } = this.viewModel;
    const c = themeColors(dark);
    const entered = this.state.entered;
    <view position="absolute" left={0} top={0} right={0} bottom={0} zIndex={10} justifyContent="center" alignItems="center" padding={20}>
      <view position="absolute" left={0} top={0} right={0} bottom={0} backgroundColor={c.overlay}
        opacity={entered ? 1 : 0} onTap={disabled ? undefined : onCancel} accessibilityNavigation="ignored" />
      <glass accessibilityId={id} accessibilityLabel={title}
        width="100%" maxWidth={300} padding={14} borderRadius={radii.alert}
        glassStyle="regular"
        glassTintColor={dark ? 'rgba(40, 40, 44, 0.72)' : 'rgba(250, 250, 253, 0.68)'}
        backgroundColor={Device.isAndroid() ? (dark ? 'rgba(38, 38, 42, 0.96)' : 'rgba(252, 252, 254, 0.96)') : undefined}
        borderWidth={0.5} borderColor={dark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(255, 255, 255, 0.75)'}
        gap={12} opacity={entered ? 1 : 0} scaleX={entered ? 1 : 0.94} scaleY={entered ? 1 : 0.94}
        boxShadow="complex 0 14 45 rgba(22, 22, 29, 0.22)">
        <view padding={8} gap={6}>
          <label value={title} color={c.ink} font={type.section} textAlign="center"
            accessibilityCategory="header" numberOfLines={0} />
          <label accessibilityId={`${id}-message`} value={message} color={c.muted} font={type.body}
            textAlign="center" numberOfLines={0} />
        </view>
        <view flexDirection="row" gap={8}>
          <view flexGrow={1} flexBasis={0}>
            <Button id={`${id}-cancel`} title={cancelTitle} variant="quiet" disabled={disabled} dark={dark} onPress={onCancel} />
          </view>
          <view flexGrow={1} flexBasis={0}>
            <Button id={`${id}-confirm`} title={confirmTitle} variant={destructive ? 'danger' : 'primary'} disabled={disabled} dark={dark} onPress={onConfirm} />
          </view>
        </view>
      </glass>
    </view>;
  }
}
