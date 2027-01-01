import { Component } from 'valdi_core/src/Component';
import { GlassElementRef } from './GlassFocusKeys';
import { GlassIcon } from './GlassIcon';
import { GlassIconName } from './GlassIconOutlines';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassPlatter } from './GlassPlatter';
import { GlassRole, glassRoleColors } from './GlassRole';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing, type } = GLASS_METRICS;
const HAIRLINE = 1;
const WELL_ICON_SIZE = 18;
const MARK_SIZE = 16;

/** The heights of a row: of one line, and of a title with a subtitle under it. */
export const LIST_ROW_HEIGHT = { single: height.control + spacing.gap, double: height.bar + spacing.cardGap };

export interface GlassListRowViewModel extends GlassElementRef {
  title: string;
  /** A second line under the title. */
  subtitle?: string;
  /** Drawn before the title, in a well. */
  icon?: GlassIconName;
  /** Colours the well: `accent`, the default, or another role. */
  iconRole?: GlassRole;
  /** The current value, in secondary text at the end of the row. */
  value?: string;
  /** Whether the row leads to another page, which a chevron at its end says. Defaults to false. */
  leads?: boolean;
  /** For a row of a choice: whether it is the chosen one, which a check marks. Leave out for any other row. */
  selected?: boolean;
  /** Colours the title: a row that deletes is `destructive`. Defaults to `normal`. */
  role?: GlassRole;
  /** Makes the whole row a button. A row that holds a control of its own has none. */
  onTap?: () => void;
  /** Draws a hairline under the row, for every row of a section but the last. Defaults to false. */
  divided?: boolean;
  /** False takes the row out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** What a screen reader says of a row with `onTap`. Defaults to the title, the subtitle and the value. */
  accessibilityLabel?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** A control at the end of the row: a `GlassToggle`, a `GlassStepper`, a `GlassColorWell`. */
  children?: unknown;
}

/**
 * A row of a list: an icon, a title with a line under it, and at the end a value, a control, a
 * check or a chevron. It is flat and as wide as its parent, for a `GlassListSection` or another
 * glass surface; wrap it in a `GlassSwipeRow` to give it actions.
 */
export class GlassListRow extends Component<GlassListRowViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { title, subtitle, icon, iconRole, value, leads, selected, role, onTap, divided, enabled, accessibilityLabel, elementRef } =
      this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = enabled === false;
    const well = glassRoleColors(theme, iconRole ?? 'accent');
    const said = [title, subtitle, value].filter(part => part !== undefined && part !== '').join(', ');
    const tappable = onTap !== undefined;
    <GlassPlatter
      elementRef={elementRef}
      flat={true}
      width="100%"
      height={subtitle === undefined ? LIST_ROW_HEIGHT.single : LIST_ROW_HEIGHT.double}
      flexDirection="row"
      alignItems="center"
      paddingLeft={spacing.cardPadding}
      paddingRight={spacing.cardPadding}
      accessibilityCategory={tappable ? 'button' : undefined}
      accessibilityLabel={tappable ? accessibilityLabel ?? said : undefined}
      accessibilityStateSelected={selected}
      accessibilityStateDisabled={disabled ? true : undefined}
      onTap={disabled ? undefined : onTap}
    >
      {icon !== undefined ? (
        <view
          key="well"
          width={height.well}
          height={height.well}
          borderRadius={radius.well}
          backgroundColor={well.fill}
          justifyContent="center"
          alignItems="center"
          marginRight={spacing.cardGap}
          opacity={disabled ? theme.disabledOpacity : 1}
        >
          <GlassIcon name={icon} size={WELL_ICON_SIZE} color={well.onFill} />
        </view>
      ) : undefined}
      <layout key="text" flexDirection="column" justifyContent="center" flexGrow={1} flexShrink={1} flexBasis={0}>
        <label
          {...type.item}
          value={title}
          color={glassRoleColors(theme, disabled ? 'normal' : role).text}
          opacity={disabled ? theme.disabledOpacity : 1}
          numberOfLines={1}
        />
        {subtitle !== undefined ? (
          <label {...type.label} value={subtitle} color={theme.secondaryText} opacity={disabled ? theme.disabledOpacity : 1} numberOfLines={1} />
        ) : undefined}
      </layout>
      {value !== undefined ? (
        <label
          key="value"
          {...type.item}
          value={value}
          color={theme.secondaryText}
          opacity={disabled ? theme.disabledOpacity : 1}
          numberOfLines={1}
          flexShrink={1}
          marginLeft={spacing.gap}
        />
      ) : undefined}
      <layout key="control" marginLeft={spacing.gap} flexDirection="row" alignItems="center">
        <slot />
      </layout>
      {selected ? <GlassIcon key="check" name="check" size={MARK_SIZE} color={theme.accentText} /> : undefined}
      {leads ? <GlassIcon key="chevron" name="chevronRight" size={MARK_SIZE} color={theme.secondaryText} /> : undefined}
      {divided ? (
        <view
          key="divider"
          position="absolute"
          left={icon === undefined ? spacing.cardPadding : spacing.cardPadding + height.well + spacing.cardGap}
          right={0}
          bottom={0}
          height={HAIRLINE}
          backgroundColor={theme.separator}
          touchEnabled={false}
        />
      ) : undefined}
    </GlassPlatter>;
  }
}
