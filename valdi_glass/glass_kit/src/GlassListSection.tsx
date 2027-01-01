import { Component } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { radius, spacing, type } = GLASS_METRICS;

export interface GlassListSectionViewModel {
  /** What the rows have in common, over the card. */
  header?: string;
  /** A word of explanation, under the card. It may take several lines. */
  footer?: string;
  glassMaterial?: GlassMaterial;
  /** Defaults to `'100%'`. */
  width?: number | string;
  marginTop?: number;
  marginBottom?: number;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** The rows: `GlassListRow`s, each in a `GlassSwipeRow` if it has actions. */
  children?: unknown;
}

/**
 * A glass card of rows, with a header over it and a footer under it: a group of settings, a day
 * of messages. It is as high as its rows, which reach its edges and are cut to its corners.
 * Every row is built; a list of hundreds is a `GlassTable`.
 */
export class GlassListSection extends Component<GlassListSectionViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { header, footer, glassMaterial, width, marginTop, marginBottom } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <layout width={width ?? '100%'} marginTop={marginTop} marginBottom={marginBottom} flexDirection="column">
      {header !== undefined ? (
        <label
          key="header"
          {...type.captionStrong}
          value={header}
          color={theme.secondaryText}
          numberOfLines={1}
          accessibilityCategory="header"
          marginLeft={spacing.cardPadding}
          marginRight={spacing.cardPadding}
          marginBottom={spacing.rowGap}
        />
      ) : undefined}
      <LiquidGlass
        key="card"
        {...GlassMaterials.panel}
        width="100%"
        borderRadius={radius.card}
        glassTint={theme.surfaceTint}
        glassMaterial={glassMaterial}
        flexDirection="column"
      >
        <view width="100%" borderRadius={radius.card} slowClipping={true} flexDirection="column">
          <slot />
        </view>
      </LiquidGlass>
      {footer !== undefined ? (
        <label
          key="footer"
          font={type.caption.font}
          value={footer}
          color={theme.secondaryText}
          numberOfLines={0}
          marginLeft={spacing.cardPadding}
          marginRight={spacing.cardPadding}
          marginTop={spacing.rowGap}
        />
      ) : undefined}
    </layout>;
  }
}
