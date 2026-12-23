import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { DisplaySettingsSource, MAX_REFRACTION_LEVEL } from '../stores/DisplaySettingsStore';
import { ExhibitCard } from './ExhibitCard';

const { bar, height, spacing, type } = GLASS_METRICS;

/**
 * Stepper pill driving a linear gauge. The level it steps is the display settings' refraction
 * level, which the navigation detail shows too.
 */
export class StepperGaugeExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly settingsSource = new DisplaySettingsSource(this);

  private step(delta: number): void {
    const level = this.settingsSource.resolve().refractionLevel;
    const next = Math.max(0, Math.min(MAX_REFRACTION_LEVEL, level + delta));
    this.animate(GlassMotion.settle, () => {
      this.settingsSource.store?.setRefractionLevel(next);
    });
  }

  private onStepDown = (): void => this.step(-1);
  private onStepUp = (): void => this.step(1);

  onRender(): void {
    const value = this.settingsSource.resolve().refractionLevel;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    <ExhibitCard
      material="stage"
      width="100%"
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={40} marginBottom={12}>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={type.title.height + type.caption.height}>
          <label {...type.title} value="Stepper + Gauge" color={primaryText} />
          <label {...type.caption} value={`玻璃折射等级：${value} / ${MAX_REFRACTION_LEVEL}`} color={secondaryText} />
        </view>
        <GlassPlatter
          width={height.control * 2 + 1}
          height={height.compact}
          borderRadius={pillRadius(height.compact)}
          fillColor={theme.controlFill}
          flexDirection="row"
          alignItems="center"
        >
          <GlassPressable width={height.control} height={height.compact} {...touchArea(height.control, height.compact)} justifyContent="center" alignItems="center" accessibilityLabel="降低折射等级" onTap={this.onStepDown}>
            <GlassIcon name="minus" size={20} color={primaryText} />
          </GlassPressable>
          <view width={1} height={20} backgroundColor={theme.separator} />
          <GlassPressable width={height.control} height={height.compact} {...touchArea(height.control, height.compact)} justifyContent="center" alignItems="center" accessibilityLabel="提高折射等级" onTap={this.onStepUp}>
            <GlassIcon name="plus" size={20} color={primaryText} />
          </GlassPressable>
        </GlassPlatter>
      </view>
      <view width="100%" height={bar.gauge} borderRadius={pillRadius(bar.gauge)} backgroundColor={theme.trackFill}>
        <OpticalView
          width={`${Math.max(4, value * 10)}%`}
          height={bar.gauge}
          borderRadius={pillRadius(bar.gauge)}
          backgroundColor={theme.accent}
        />
      </view>
    </ExhibitCard>;
  }
}
