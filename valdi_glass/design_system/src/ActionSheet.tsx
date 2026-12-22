import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { Button } from './Button';
import { Icon } from './Icon';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

export type ActionSheetAction = {
  id: string;
  title: string;
  destructive?: boolean;
  disabled?: boolean;
  onPress(): void;
};

type Props = {
  id: string;
  title?: string;
  message?: string;
  actions: readonly ActionSheetAction[];
  primaryAction?: ActionSheetAction;
  cancelTitle?: string;
  bottomInset?: number;
  reduceMotion?: boolean;
  closeSignal?: number;
  dark?: boolean;
  onCancel(): void;
};

type State = {
  entered: boolean;
  closing: boolean;
  pressingId: string | null;
};

/** Mount until the dismissal callback fires, so the panel can finish its exit. */
export class ActionSheet extends StatefulComponent<Props, State> {
  state: State = { entered: false, closing: false, pressingId: null };
  private panelHeight = 0;
  private enterTimer?: ReturnType<typeof setTimeout>;
  private dismissing = false;

  onCreate(): void {
    if (this.viewModel.reduceMotion) this.setState({ entered: true });
  }

  onViewModelUpdate(previous?: Readonly<Props>): void {
    if (previous && previous.closeSignal !== this.viewModel.closeSignal) this.cancel();
  }

  onDestroy(): void {
    clearTimeout(this.enterTimer);
  }

  private onPanelLayout(height: number): void {
    if (height <= 0) return;
    this.panelHeight = height;
    if (this.state.entered || this.dismissing || this.enterTimer !== undefined) return;
    this.enterTimer = setTimeout(() => {
      this.enterTimer = undefined;
      if (this.dismissing || this.isDestroyed()) return;
      this.animate({ stiffness: 340, damping: 34 }, () => this.setState({ entered: true }));
    }, 16);
  }

  private dismiss(onDismiss: () => void): void {
    if (this.dismissing) return;
    this.dismissing = true;
    if (this.viewModel.reduceMotion || !this.state.entered) {
      onDismiss();
      return;
    }
    this.animate({
      duration: 0.22,
      curve: AnimationCurve.EaseIn,
      completion: () => {
        if (!this.isDestroyed()) onDismiss();
      },
    }, () => this.setState({ entered: false, closing: true, pressingId: null }));
  }

  private cancel(): void {
    this.dismiss(() => this.viewModel.onCancel());
  }

  onRender(): void {
    const {
      id, title, message, actions, primaryAction, cancelTitle = '关闭', bottomInset = 0, dark,
    } = this.viewModel;
    const { entered, closing, pressingId } = this.state;
    const c = themeColors(dark);
    const bottom = Math.max(bottomInset, 12);
    <view position="absolute" top={0} left={0} right={0} bottom={0}
      zIndex={10} justifyContent="flex-end" alignItems="center" padding={12} paddingBottom={bottom}>
      <view position="absolute" top={0} left={0} right={0} bottom={0} backgroundColor={c.overlay}
        opacity={entered ? 1 : 0} onTap={() => this.cancel()} accessibilityNavigation="ignored" />
      <view accessibilityId={id} width="100%" maxWidth={460} maxHeight="88%"
        onLayout={frame => this.onPanelLayout(frame.height)} onTap={() => {}}
        translationY={entered ? 0 : (this.panelHeight || 700) + bottom}
        backgroundColor={c.surface} borderRadius={radii.alert} flexShrink={1}
        boxShadow="complex 0 12 32 rgba(20, 20, 30, 0.18)" slowClipping={true}>
        <view flexDirection="row" alignItems="center" paddingLeft={20} paddingRight={10} paddingTop={8}>
          <view flexGrow={1} flexShrink={1} minWidth={0}>
            {title && <label value={title} font={type.section} color={c.ink}
              numberOfLines={0} accessibilityCategory="header" />}
          </view>
          <view accessibilityId={`${id}-cancel`} accessibilityLabel={cancelTitle}
            accessibilityCategory="button" accessibilityStateDisabled={closing}
            width={44} height={44} alignItems="center" justifyContent="center"
            opacity={pressingId === 'close' ? 0.6 : 1}
            onTouchStart={() => this.setState({ pressingId: 'close' })}
            onTouchEnd={() => this.setState({ pressingId: null })}
            onTap={() => { triggerHaptic('light'); this.cancel(); }}>
            <view width={34} height={34} borderRadius={radii.pill} backgroundColor={c.trackSoft}
              alignItems="center" justifyContent="center">
              <Icon name="close" size={17} color={c.ink} />
            </view>
          </view>
        </view>
        <scroll flexShrink={1} paddingLeft={20} paddingRight={20} paddingBottom={18} gap={10}>
          {message && <label value={message} font={type.body} color={c.muted} numberOfLines={0} />}
          {actions.forEach(action => {
            const disabled = closing || Boolean(action.disabled);
            <view key={action.id}>
              <view height={0.5} backgroundColor={c.border} />
              <view accessibilityId={`${id}-${action.id}`} accessibilityLabel={action.title}
              accessibilityCategory="button" accessibilityStateDisabled={disabled}
              minHeight={48} justifyContent="center"
              opacity={disabled ? 0.52 : pressingId === action.id ? 0.6 : 1}
              onTouchStart={disabled ? undefined : () => this.setState({ pressingId: action.id })}
              onTouchEnd={() => this.setState({ pressingId: null })}
              onTap={disabled ? undefined : () => {
                triggerHaptic('light');
                this.dismiss(action.onPress);
              }}>
              <label value={action.title} font={type.body} color={action.destructive ? c.danger : c.ink}
                numberOfLines={0} />
              </view>
            </view>;
          })}
          {primaryAction && <Button id={`${id}-${primaryAction.id}`} title={primaryAction.title}
            variant={primaryAction.destructive ? 'danger' : 'primary'} emphasis="ink"
            dark={dark} disabled={closing || primaryAction.disabled}
            onPress={() => this.dismiss(primaryAction.onPress)} />}
        </scroll>
      </view>
    </view>;
  }
}
