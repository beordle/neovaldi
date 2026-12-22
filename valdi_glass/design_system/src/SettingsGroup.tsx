import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { Icon, IconName } from './Icon';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type GroupProps = { title: string; dark?: boolean };

export class SettingsGroup extends Component<GroupProps> {
  onRender(): void {
    const c = themeColors(this.viewModel.dark);
    <view gap={7}>
      <label value={this.viewModel.title} color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
      <view borderRadius={radii.group} backgroundColor={c.surface} slowClipping={true}>
        <slot />
      </view>
    </view>;
  }
}

type RowProps = {
  id?: string;
  title: string;
  subtitle?: string;
  detail?: string;
  icon?: IconName;
  showChevron?: boolean;
  destructive?: boolean;
  selected?: boolean;
  disabled?: boolean;
  divider?: boolean;
  dark?: boolean;
  onSelect(): void;
};

type RowState = { pressing: boolean };

export class SettingsRow extends StatefulComponent<RowProps, RowState> {
  state: RowState = { pressing: false };

  onRender(): void {
    const { id, title, subtitle, detail, icon, showChevron = true, destructive, selected, disabled, divider, dark, onSelect } = this.viewModel;
    const c = themeColors(dark);
    const pressing = this.state.pressing && !disabled;
    const trailingIcon: IconName | undefined = selected ? 'check' : (icon ?? (showChevron && !disabled ? 'chevronRight' : undefined));
    const titleColor = disabled ? c.disabled : destructive ? c.danger : c.ink;
    <view>
      {divider && <view height={0.5} marginLeft={16} backgroundColor={c.border} />}
      <view minHeight={52} paddingLeft={16} paddingRight={16} paddingTop={10} paddingBottom={10} gap={8}
        flexDirection="row" alignItems="center"
        backgroundColor={pressing ? c.trackSubtle : undefined}
        opacity={disabled && !showChevron ? 0.45 : 1}
        accessibilityId={id} accessibilityLabel={detail ? `${title}，${detail}` : subtitle ? `${title}，${subtitle}` : title}
        accessibilityCategory="button"
        accessibilityStateSelected={selected} accessibilityStateDisabled={disabled}
        touchAreaExtension={2}
        onTouchStart={disabled ? undefined : () => this.setState({ pressing: true })}
        onTouchEnd={disabled ? undefined : () => this.setState({ pressing: false })}
        onTap={disabled ? undefined : () => { triggerHaptic('light'); onSelect(); }}>
        {subtitle ? <view flexGrow={1} flexShrink={1} minWidth={0} gap={3}>
          <label value={title} font={type.body} color={titleColor} numberOfLines={0} />
          <label value={subtitle} font={type.detail} color={c.muted} numberOfLines={0} />
        </view> : <label value={title} font={type.body} color={titleColor}
          flexGrow={1} flexShrink={1} minWidth={0} numberOfLines={0} />}
        {detail && <label value={detail} font={type.body} color={disabled ? c.disabled : c.muted}
          maxWidth="58%" flexShrink={1} textAlign="right" numberOfLines={1} />}
        {trailingIcon && <view width={18} alignItems="flex-end" justifyContent="center" accessibilityNavigation="ignored">
          <Icon name={trailingIcon} size={15} color={selected ? c.accent : destructive ? c.danger : c.disabled} />
        </view>}
      </view>
    </view>;
  }
}
