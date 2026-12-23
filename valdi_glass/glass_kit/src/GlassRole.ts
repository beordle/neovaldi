import { GlassTheme } from './GlassTheme';

/**
 * What a control is for, which is what colours it: `normal` for most, `accent` for the main
 * action or what is on or chosen, `destructive` for what deletes or cannot be undone, `positive`
 * for what went well, `warning` for what needs attention. The names are the theme's own: each
 * role but `normal` is a family of tokens of that name (`accent`, `onAccent`, `accentText`,
 * `accentTint`, `onAccentTint`).
 */
export type GlassRole = 'normal' | 'accent' | 'destructive' | 'positive' | 'warning';

/** The colours a role gives a control, each in the form the control's surface needs. */
export interface GlassRoleColors {
  /** Tint of a control that is glass of its own, and the text and icons on it. */
  tint: string;
  onTint: string;
  /** The tint while a pointer is over the control. */
  tintHover: string;
  /** Fill of a flat control drawn on a glass surface, and the text and icons on it. */
  fill: string;
  onFill: string;
  /**
   * The fill while a pointer is over the control. Undefined for `normal`: a neutral fill takes
   * the theme's `hoverWash` over it, as `GlassPressable` lays it.
   */
  fillHover?: string;
  /** The role as the colour of text or an icon set directly on a glass surface. */
  text: string;
}

/**
 * The colours of `role` in `theme`. The three forms are not interchangeable: an opaque fill
 * takes `fill` and `onFill`, glass takes `tint` and `onTint`, text on a surface takes `text`.
 * `normal` is a neutral control: the control tint and fill, with primary text.
 */
export function glassRoleColors(theme: GlassTheme, role: GlassRole = 'normal'): GlassRoleColors {
  switch (role) {
    case 'accent':
      return {
        tint: theme.accentTint,
        onTint: theme.onAccentTint,
        tintHover: theme.accentTintHover,
        fill: theme.accent,
        onFill: theme.onAccent,
        fillHover: theme.accentHover,
        text: theme.accentText,
      };
    case 'destructive':
      return {
        tint: theme.destructiveTint,
        onTint: theme.onDestructiveTint,
        tintHover: theme.destructiveTintHover,
        fill: theme.destructive,
        onFill: theme.onDestructive,
        fillHover: theme.destructiveHover,
        text: theme.destructiveText,
      };
    case 'positive':
      return {
        tint: theme.positiveTint,
        onTint: theme.onPositiveTint,
        tintHover: theme.positiveTintHover,
        fill: theme.positive,
        onFill: theme.onPositive,
        fillHover: theme.positiveHover,
        text: theme.positiveText,
      };
    case 'warning':
      return {
        tint: theme.warningTint,
        onTint: theme.onWarningTint,
        tintHover: theme.warningTintHover,
        fill: theme.warning,
        onFill: theme.onWarning,
        fillHover: theme.warningHover,
        text: theme.warningText,
      };
    default:
      return {
        tint: theme.controlTint,
        onTint: theme.primaryText,
        tintHover: theme.controlTintHover,
        fill: theme.controlFill,
        onFill: theme.primaryText,
        text: theme.primaryText,
      };
  }
}
