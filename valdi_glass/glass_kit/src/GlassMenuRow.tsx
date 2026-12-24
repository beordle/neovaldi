import { Component } from 'valdi_core/src/Component';
import { GlassElementRef } from './GlassFocusKeys';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GLASS_METRICS, touchExtension } from './GlassMetrics';
import { GlassPlatter } from './GlassPlatter';
import { GlassRole, glassRoleColors } from './GlassRole';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** Thickness of the line between two rows. */
const HAIRLINE = 1;

export interface GlassMenuRowViewModel extends GlassElementRef {
  title: string;
  onTap: () => void;
  /** Drawn before the title. */
  icon?: GlassIconName;
  /** Drawn at the end of the row in secondary text: a shortcut, a current value. */
  detail?: string;
  /** Colours the title and the icon with the role's text colour. Defaults to `normal`. */
  role?: GlassRole;
  /** What a screen reader says. Defaults to the title. */
  accessibilityLabel?: string;
  /**
   * For a row of a single-choice menu: whether it is the chosen one, which washes it with the
   * accent and marks it with a check. Leave out for a row that is an action.
   */
  selected?: boolean;
  /**
   * Whether the arrow keys are on the row, in a list whose highlight they move: the row then
   * shows a recess, and a chosen row, which has a fill of its own, takes the `hoverWash` over it.
   */
  highlighted?: boolean;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Draws a hairline under the row, for every row of a menu but the last. Defaults to false. */
  divided?: boolean;
  /** Centres the title, as an action sheet does. Defaults to false, the title at the leading edge. */
  centered?: boolean;
  /** Space under the row: `GLASS_METRICS.spacing.rowGap` for every row but the last. */
  marginBottom?: number;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A row of a menu, a popover or an action sheet, with an optional icon. It has no fill of its own:
 * the menu's glass shows through, a hairline separates it from the next row, and a fill appears
 * under a finger. Fills the width of its parent.
 */
export class GlassMenuRow extends Component<GlassMenuRowViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { title, icon, detail, role, selected, highlighted, centered, divided, marginBottom } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { height, radius, spacing, type } = GLASS_METRICS;
    const disabled = this.viewModel.enabled === false;
    const color = glassRoleColors(theme, disabled ? 'normal' : role).text;
    const contentOpacity = disabled ? theme.disabledOpacity : undefined;
    <GlassPlatter
      width="100%"
      height={height.menuRow}
      borderRadius={radius.row}
      marginBottom={marginBottom}
      elementRef={this.viewModel.elementRef}
      flat
      touchAreaExtensionTop={touchExtension(height.menuRow)}
      touchAreaExtensionBottom={touchExtension(height.menuRow)}
      fillColor={selected ? theme.accentWash : highlighted ? theme.platterHoverFill : undefined}
      flexDirection="row"
      alignItems="center"
      justifyContent={centered ? 'center' : 'flex-start'}
      paddingLeft={spacing.tilePadding}
      paddingRight={spacing.tilePadding}
      accessibilityLabel={this.viewModel.accessibilityLabel ?? title}
      accessibilityStateSelected={selected}
      accessibilityStateDisabled={disabled ? true : undefined}
      onTap={disabled ? undefined : this.viewModel.onTap}
    >
      {selected && highlighted ? (
        <view
          key="highlight"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          borderRadius={radius.row}
          backgroundColor={theme.hoverWash}
          touchEnabled={false}
          accessibilityNavigation="ignored"
        />
      ) : undefined}
      {icon !== undefined ? <GlassIcon name={icon} size={16} color={color} opacity={contentOpacity} marginRight={spacing.rowGap} /> : undefined}
      <label
        {...(selected === false ? type.item : type.title)}
        value={title}
        color={color}
        opacity={contentOpacity}
        flexGrow={centered ? 0 : 1}
        flexShrink={1}
      />
      {detail !== undefined ? (
        <label {...type.label} value={detail} color={theme.secondaryText} opacity={contentOpacity} marginLeft={spacing.gap} />
      ) : undefined}
      {selected ? <GlassIcon name="check" size={18} color={theme.accentText} opacity={contentOpacity} /> : undefined}
      {divided ? (
        <view
          position="absolute"
          left={spacing.tilePadding}
          right={spacing.tilePadding}
          bottom={-(marginBottom ?? 0) / 2}
          height={HAIRLINE}
          backgroundColor={theme.separator}
        />
      ) : undefined}
    </GlassPlatter>;
  }
}
