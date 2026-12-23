import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface StepperGaugeViewModel {
  t: ThemeTokens;
  /** 0..10. Owned by the gallery because the navigation detail shows it too. */
  value: number;
  onChange: (value: number) => void;
}

/** Stepper pill driving a linear gauge. */
export class StepperGaugeExhibit extends Component<StepperGaugeViewModel> {
  private step(delta: number): void {
    const next = Math.max(0, Math.min(10, this.viewModel.value + delta));
    this.animate(GlassMotion.settle, () => {
      this.viewModel.onChange(next);
    });
  }

  private onStepDown = (): void => this.step(-1);
  private onStepUp = (): void => this.step(1);

  onRender(): void {
    const { t, value } = this.viewModel;
    const { isLight, primaryText, subText, cardTint, liveRefract, activeMaterial, cardBlur } = t;
    <LiquidGlass
      {...GlassMaterials.stage}
      width="100%"
      height={118}
      marginBottom={12}
      borderRadius={24}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={40} marginBottom={12}>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={38}>
          <label value="Stepper + Gauge" font={systemBoldFont(15)} color={primaryText} height={20} />
          <label value={`玻璃折射等级：${value} / 10`} font={systemFont(11)} color={subText} height={16} />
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
          backgroundColorEnd={t.theme.accent}
          gradAngle={0}
        />
      </view>
    </LiquidGlass>;
  }
}
