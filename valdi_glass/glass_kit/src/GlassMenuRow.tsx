import { Component } from 'valdi_core/src/Component';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GLASS_METRICS, touchExtension } from './GlassMetrics';
import { GlassPlatter } from './GlassPlatter';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** Thickness of the line between two rows. */
const HAIRLINE = 1;

export type GlassMenuRowRole = 'normal' | 'accent' | 'destructive';

export interface GlassMenuRowViewModel {
  title: string;
  onTap: () => void;
  /** Drawn before the title. */
  icon?: GlassIconName;
  /** `accent` and `destructive` colour the title and the icon. Defaults to `normal`. */
  role?: GlassMenuRowRole;
  /**
   * For a row of a single-choice menu: whether it is the chosen one, which washes it with the
   * accent and marks it with a check. Leave out for a row that is an action.
   */
  selected?: boolean;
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
    const { title, icon, role, selected, centered, divided, marginBottom } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { height, radius, spacing, type } = GLASS_METRICS;
    const color = role === 'accent' ? theme.accentText : role === 'destructive' ? theme.destructiveText : theme.primaryText;
    <GlassPlatter
      width="100%"
      height={height.menuRow}
      borderRadius={radius.row}
      marginBottom={marginBottom}
      flat
      touchAreaExtensionTop={touchExtension(height.menuRow)}
      touchAreaExtensionBottom={touchExtension(height.menuRow)}
      fillColor={selected ? theme.accentWash : undefined}
      flexDirection="row"
      alignItems="center"
      justifyContent={centered ? 'center' : 'flex-start'}
      paddingLeft={spacing.tilePadding}
      paddingRight={spacing.tilePadding}
      accessibilityLabel={title}
      accessibilityStateSelected={selected}
      onTap={this.viewModel.onTap}
    >
      {icon !== undefined ? <GlassIcon name={icon} size={16} color={color} marginRight={spacing.rowGap} /> : undefined}
      <label
        {...(selected === false ? type.item : type.title)}
        value={title}
        color={color}
        flexGrow={centered ? 0 : 1}
        flexShrink={1}
      />
      {selected ? <GlassIcon name="check" size={18} color={theme.accentText} /> : undefined}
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
