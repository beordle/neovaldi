import { Component } from 'valdi_core/src/Component';
import { gaugeFill } from './GlassGeometry';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassRole, glassRoleColors } from './GlassRole';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassGaugeViewModel {
  /** How much of the bar is filled, from 0 to 1. */
  value: number;
  /** Fills the bar with the role's colour: `positive` for something finished. Defaults to `accent`. */
  role?: GlassRole;
  /** What a screen reader says the bar measures. With it, the bar also says its value in percent. */
  accessibilityLabel?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A bar that shows a value and takes no touch: a gauge, a progress bar. Fills the width of its
 * parent. The fill never quite empties, so the bar shows where it starts. It follows `value` as
 * given; to have it grow on a spring, change the value inside `animate`.
 */
export class GlassGauge extends Component<GlassGaugeViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { value, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const thickness = GLASS_METRICS.bar.gauge;
    const filled = gaugeFill(value);
    <view
      width="100%"
      height={thickness}
      borderRadius={pillRadius(thickness)}
      backgroundColor={theme.trackFill}
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={accessibilityLabel === undefined ? undefined : `${Math.round(Math.max(0, Math.min(1, value)) * 100)}%`}
    >
      <OpticalView
        width={`${filled}%`}
        height={thickness}
        borderRadius={pillRadius(thickness)}
        backgroundColor={glassRoleColors(theme, this.viewModel.role ?? 'accent').fill}
      />
    </view>;
  }
}
