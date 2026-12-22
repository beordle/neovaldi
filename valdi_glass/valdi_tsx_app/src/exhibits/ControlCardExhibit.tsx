import { concentricRadius, GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { refractStrengthFor } from '../theme/tokens';
import { Exhibit, ExhibitViewModel } from './Exhibit';

// The control card and the padding its tiles are inset by; the tiles' corners follow from both.
const CARD_RADIUS = 24;
const CARD_PADDING = 12;

/** Slider position of each step the − and + buttons move between. */
const STEP_RATIOS = [0.06, 0.28, 0.52, 0.76, 1.0];

export interface ControlCardViewModel extends ExhibitViewModel {
  /** The refraction every card on the page currently uses, from 0 to 1. */
  refraction: number;
  /** Called when the slider settles on a value, so the other cards can take it over. */
  onRefractionChange: (value: number) => void;
}

interface ControlCardState {
  wifiOn: boolean;
  airdropOn: boolean;
  sliderLevel: number; // 0..4, the step the − and + buttons count from
  sliderPos: number;   // 0..1, follows the finger
}

/**
 * Control Center card: Wi-Fi and AirDrop tiles over the refraction slider. The card bends by the
 * slider's live position while it is dragged; the rest of the page follows once it settles.
 */
export class ControlCardExhibit extends Exhibit<ControlCardViewModel, ControlCardState> {
  state: ControlCardState = {
    wifiOn: true,
    airdropOn: true,
    sliderLevel: 3,
    sliderPos: this.viewModel.refraction,
  };

  protected memoryKey(): string {
    return 'controlCard';
  }

  private onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn });
  };

  private onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn });
  };

  private onSliderChange = (value: number): void => {
    this.setState({ sliderPos: value });
  };

  private onSliderChangeEnd = (value: number): void => {
    this.setState({ sliderLevel: Math.round(value * 4) });
    this.viewModel.onRefractionChange(this.state.sliderPos);
  };

  private stepSlider(delta: number): void {
    const nextLevel = Math.max(0, Math.min(4, this.state.sliderLevel + delta));
    this.animateSpring({ sliderLevel: nextLevel, sliderPos: STEP_RATIOS[nextLevel] }, GlassMotion.select);
    this.viewModel.onRefractionChange(STEP_RATIOS[nextLevel]);
  }

  private onStepDown = (): void => this.stepSlider(-1);
  private onStepUp = (): void => this.stepSlider(1);

  onRender(): void {
    const s = this.state;
    const { theme, isLight, primaryText, subText, cardTint, activeMatFlags, cardBlur } = this.viewModel.t;
    <LiquidGlass
      width="100%"
      height={188}
      marginBottom={10}
      borderRadius={CARD_RADIUS}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      bevelWidth={11}
      refractStrength={refractStrengthFor(s.sliderPos)}
      rimIntensity={0.82}
      materialFlags={activeMatFlags}
      flexDirection="column"
      padding={CARD_PADDING}
    >
      <view flexDirection="row" height={78} marginBottom={8}>
        <GlassPlatter
          light={isLight}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={78}
          marginRight={10}
          borderRadius={concentricRadius(CARD_RADIUS, CARD_PADDING)}
          flexDirection="column"
          padding={10}
          onTap={this.onToggleWifi}
        >
          <view
            width={26}
            height={26}
            borderRadius={9}
            backgroundColor={s.wifiOn ? '#0A84FF' : 'rgba(255,255,255,0.28)'}
            justifyContent="center"
            alignItems="center"
            marginBottom={6}
          >
            <label value="✦" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={20} height={18} />
          </view>
          <label value="Wi-Fi" font={systemBoldFont(14)} color={primaryText} height={18} />
          <label value={s.wifiOn ? 'Tahoe-5G' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
        </GlassPlatter>
        <GlassPlatter
          light={isLight}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={78}
          borderRadius={concentricRadius(CARD_RADIUS, CARD_PADDING)}
          flexDirection="column"
          padding={10}
          onTap={this.onToggleAirdrop}
        >
          <view
            width={26}
            height={26}
            borderRadius={9}
            backgroundColor={s.airdropOn ? '#30D158' : 'rgba(255,255,255,0.28)'}
            justifyContent="center"
            alignItems="center"
            marginBottom={6}
          >
            <label value="◎" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={20} height={18} />
          </view>
          <label value="AirDrop" font={systemBoldFont(14)} color={primaryText} height={18} />
          <label value={s.airdropOn ? '仅限联系人' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
        </GlassPlatter>
      </view>

      <label
        value={`液态折射强度 · ${Math.round(s.sliderPos * 100)}%`}
        font={systemBoldFont(12)}
        color={subText}
        height={18}
        marginBottom={8}
      />
      <view flexDirection="row" alignItems="center" height={36}>
        <GlassPressable
          width={40}
          height={36}
          borderRadius={18}
          backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.20)'}
          justifyContent="center"
          alignItems="center"
          marginRight={10}
          onTap={this.onStepDown}
        >
          <label value="−" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
        </GlassPressable>

        <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}>
          <GlassSlider
            value={s.sliderPos}
            onChange={this.onSliderChange}
            onChangeEnd={this.onSliderChangeEnd}
            theme={theme}
            accessibilityLabel="液态折射强度"
          />
        </layout>

        <GlassPressable
          width={40}
          height={36}
          borderRadius={18}
          backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.20)'}
          justifyContent="center"
          alignItems="center"
          onTap={this.onStepUp}
        >
          <label value="+" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
        </GlassPressable>
      </view>
    </LiquidGlass>;
  }
}
