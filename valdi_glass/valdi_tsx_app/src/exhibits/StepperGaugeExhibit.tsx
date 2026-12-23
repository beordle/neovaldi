import { GlassGauge } from 'glass_kit/src/GlassGauge';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassStepper } from 'glass_kit/src/GlassStepper';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { DisplaySettingsSource, MAX_REFRACTION_LEVEL } from '../stores/DisplaySettingsStore';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

/**
 * Stepper pill driving a linear gauge. The level it steps is the display settings' refraction
 * level, which the navigation detail shows too.
 */
export class StepperGaugeExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly settingsSource = new DisplaySettingsSource(this);

  private onLevel = (level: number): void => {
    this.animate(GlassMotion.settle, () => {
      this.settingsSource.store?.setRefractionLevel(level);
    });
  };

  onRender(): void {
    const value = this.settingsSource.resolve().refractionLevel;
    const { primaryText, secondaryText } = this.themeSource.resolve();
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
        <GlassStepper
          value={value}
          onChange={this.onLevel}
          max={MAX_REFRACTION_LEVEL}
          decrementLabel="降低折射等级"
          incrementLabel="提高折射等级"
        />
      </view>
      <GlassGauge value={value / MAX_REFRACTION_LEVEL} />
    </ExhibitCard>;
  }
}
