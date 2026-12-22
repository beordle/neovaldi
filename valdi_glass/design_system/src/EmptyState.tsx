import { Component } from 'valdi_core/src/Component';
import { Button } from './Button';
import { Icon, IconName } from './Icon';
import { radii, themeColors, type } from './tokens';

type Props = {
  id?: string;
  icon?: IconName;
  title: string;
  description: string;
  actionTitle?: string;
  dark?: boolean;
  onAction?(): void;
};

/** Cross-platform centered empty state container with optional primary action. */
export class EmptyState extends Component<Props> {
  onRender(): void {
    const { id, icon = 'sparkle', title, description, actionTitle, dark, onAction } = this.viewModel;
    const c = themeColors(dark);
    <view accessibilityId={id} padding={24} borderRadius={radii.group} backgroundColor={c.surface}
      alignItems="center" gap={10}>
      <view width={48} height={48} borderRadius={24} backgroundColor={c.trackSoft}
        alignItems="center" justifyContent="center" accessibilityNavigation="ignored">
        <Icon name={icon} size={24} color={c.accent} />
      </view>
      <label value={title} font={type.section} color={c.ink} textAlign="center" />
      <label value={description} font={type.detail} color={c.muted} textAlign="center" numberOfLines={0} />
      {actionTitle && onAction && <view paddingTop={4}>
        <Button id={id ? `${id}-action` : 'empty-state-action'} title={actionTitle} dark={dark} onPress={onAction} />
      </view>}
    </view>;
  }
}
