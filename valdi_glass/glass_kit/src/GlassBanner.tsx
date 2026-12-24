import { Component } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { GlassRole, glassRoleColors } from './GlassRole';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const HEIGHT = GLASS_METRICS.space(16);
const WELL_SIZE = GLASS_METRICS.space(9);
const ICON_SIZE = 22;
/** How far beyond the screen edge the closed banner travels, past its own height. */
const PARKED_MARGIN = GLASS_METRICS.space(8);

export interface GlassBannerViewModel {
  open: boolean;
  /** Called when the banner is tapped, and when it is swept back up. Without it the banner takes no drag. */
  onDismiss?: () => void;
  title: string;
  /** A line under the title. */
  message?: string;
  /** Drawn in a round well before the text, which takes the colour of `role`. Without one there is no well. */
  icon?: GlassIconName;
  /** What kind of news the banner brings: `positive` for something done. Defaults to `accent`. */
  role?: GlassRole;
  /** Top of the banner while showing, clear of system UI. Defaults to 0. */
  top?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A capsule that drops in from above the screen with a piece of news, beside whatever else is
 * showing: the screen stays in use. A tap, or a drag upward, sends it back. It follows `open`; change it inside
 * `animate` to have it slide. Place it as `GlassOverlay` is placed.
 */
export class GlassBanner extends Component<GlassBannerViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { open, onDismiss, title, message, icon, glassMaterial } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const colors = glassRoleColors(theme, this.viewModel.role ?? 'accent');
    const top = this.viewModel.top ?? 0;
    const { type } = GLASS_METRICS;
    <GlassOverlay open={open} placement="top" modal={false} edgeInset={top} transition="slide" travel={HEIGHT + top + PARKED_MARGIN} onDismiss={onDismiss} dragToDismiss={onDismiss !== undefined}>
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="92%"
        height={HEIGHT}
        borderRadius={pillRadius(HEIGHT)}
        glassTint={theme.panelTint}
        glassMaterial={glassMaterial}
        flexDirection="row"
        alignItems="center"
        // The well is concentric with the end of the capsule.
        paddingLeft={icon !== undefined ? (HEIGHT - WELL_SIZE) / 2 : GLASS_METRICS.space(5)}
        paddingRight={GLASS_METRICS.space(4)}
        onTap={onDismiss}
      >
        {icon !== undefined ? (
          <view
            width={WELL_SIZE}
            height={WELL_SIZE}
            borderRadius={pillRadius(WELL_SIZE)}
            backgroundColor={colors.fill}
            justifyContent="center"
            alignItems="center"
            marginRight={GLASS_METRICS.space(3)}
          >
            <GlassIcon name={icon} size={ICON_SIZE} color={colors.onFill} />
          </view>
        ) : undefined}
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center">
          <label {...type.title} value={title} color={theme.primaryText} />
          {message !== undefined ? <label {...type.caption} value={message} color={theme.secondaryText} /> : undefined}
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
