import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DisplaySettingsSource, MAX_REFRACTION_LEVEL } from '../stores/DisplaySettingsStore';
import { ExhibitCard } from './ExhibitCard';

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
    const { isLight, primaryText, secondaryText } = theme;
    <ExhibitCard
      material="stage"
      width="100%"
      height={118}
      marginBottom={12}
      borderRadius={24}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={40} marginBottom={12}>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={38}>
          <label value="Stepper + Gauge" font={systemBoldFont(15)} color={primaryText} height={20} />
          <label value={`玻璃折射等级：${value} / ${MAX_REFRACTION_LEVEL}`} font={systemFont(11)} color={secondaryText} height={16} />
        </view>
        <GlassPlatter
          width={108}
          height={38}
          borderRadius={19}
          flexDirection="row"
          alignItems="center"
        >
          <GlassPressable width={53} height={38} justifyContent="center" alignItems="center" accessibilityLabel="降低折射等级" onTap={this.onStepDown}>
            <GlassIcon name="minus" size={20} color={primaryText} />
          </GlassPressable>
          <view width={1} height={20} backgroundColor="rgba(255,255,255,0.28)" />
          <GlassPressable width={53} height={38} justifyContent="center" alignItems="center" accessibilityLabel="提高折射等级" onTap={this.onStepUp}>
            <GlassIcon name="plus" size={20} color={primaryText} />
          </GlassPressable>
        </GlassPlatter>
      </view>
      <view width="100%" height={12} borderRadius={6} backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.16)'}>
        <OpticalView
          width={`${Math.max(4, value * 10)}%`}
          height={12}
          borderRadius={6}
          backgroundColor="#30D158"
          backgroundColorEnd={theme.accent}
          gradAngle={0}
        />
      </view>
    </ExhibitCard>;
  }
}
