import { StatefulComponent } from 'valdi_core/src/Component';
import { Icon, IconName } from './Icon';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type Tone = 'info' | 'success' | 'warning' | 'danger';

type Props = {
  id?: string;
  tone?: Tone;
  title: string;
  message?: string;
  actionTitle?: string;
  dark?: boolean;
  onAction?(): void;
  onDismiss?(): void;
};

type State = { pressing: 'action' | 'dismiss' | null };

const toneStyles: Record<Tone, { bg: string; darkBg: string; fg: string; icon: IconName }> = {
  info: { bg: '#EBF0FC', darkBg: 'rgba(76, 126, 255, 0.20)', fg: '#2850C3', icon: 'info' },
  success: { bg: '#E8F8EE', darkBg: 'rgba(48, 209, 88, 0.20)', fg: '#1D7A39', icon: 'check' },
  warning: { bg: '#FEF4E4', darkBg: 'rgba(255, 159, 10, 0.20)', fg: '#9C5B00', icon: 'warning' },
  danger: { bg: '#FBE7E9', darkBg: 'rgba(255, 69, 58, 0.20)', fg: '#AD2134', icon: 'warning' },
};

/** Cross-platform inline status banner with optional action and dismiss controls. */
export class Banner extends StatefulComponent<Props, State> {
  state: State = { pressing: null };

  onRender(): void {
    const { id, tone = 'info', title, message, actionTitle, dark, onAction, onDismiss } = this.viewModel;
    const c = themeColors(dark);
    const style = toneStyles[tone];
    <view accessibilityId={id} paddingLeft={14} paddingRight={12} paddingTop={12} paddingBottom={12}
      borderRadius={radii.group} backgroundColor={dark ? style.darkBg : style.bg} flexDirection="row" alignItems="center" gap={10}>
      <view width={26} height={26} borderRadius={13} backgroundColor={style.fg}
        justifyContent="center" alignItems="center" accessibilityNavigation="ignored">
        <Icon name={style.icon} size={14} color="#FFFFFF" />
      </view>
      <view flexGrow={1} flexShrink={1} minWidth={0} gap={2}>
        <label value={title} font={type.button} color={c.ink} numberOfLines={0} />
        {message && <label value={message} font={type.detail} color={c.muted} numberOfLines={0} />}
      </view>
      {actionTitle && onAction && <view class="oc-pill-button"
        accessibilityId={id ? `${id}-action` : 'banner-action'} accessibilityLabel={actionTitle}
        accessibilityCategory="button" touchAreaExtension={6}
        onTouchStart={() => this.setState({ pressing: 'action' })}
        onTouchEnd={() => this.setState({ pressing: null })}
        onTap={() => { triggerHaptic('light'); onAction(); }}
        opacity={this.state.pressing === 'action' ? 0.72 : 1}
        minHeight={36} paddingLeft={10} paddingRight={10}
        borderRadius={radii.pill} backgroundColor={c.surface} justifyContent="center" alignItems="center">
        <label value={actionTitle} font={type.detail} color={dark ? c.accent : style.fg} />
      </view>}
      {onDismiss && <view accessibilityId={id ? `${id}-dismiss` : 'banner-dismiss'} accessibilityLabel="关闭提示"
        accessibilityCategory="button" touchAreaExtension={8}
        onTouchStart={() => this.setState({ pressing: 'dismiss' })}
        onTouchEnd={() => this.setState({ pressing: null })}
        onTap={() => { triggerHaptic('light'); onDismiss(); }}
        opacity={this.state.pressing === 'dismiss' ? 0.6 : 1}
        width={40} height={40}
        justifyContent="center" alignItems="center">
        <Icon name="close" size={14} color={c.muted} />
      </view>}
    </view>;
  }
}
