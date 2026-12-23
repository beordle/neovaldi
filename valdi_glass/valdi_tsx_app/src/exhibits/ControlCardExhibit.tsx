import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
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

/** The refraction values the − and + buttons move between. */
const STEP_RATIOS = [0.06, 0.28, 0.52, 0.76, 1.0];
/** Two values closer than this count as the same step. */
const STEP_TOLERANCE = 0.005;

export interface ControlCardViewModel extends ExhibitViewModel {
  /** The refraction every card on the page currently uses, from 0 to 1. The slider shows it. */
  refraction: number;
  /** Called when the slider settles on a value or a step button is tapped, to change `refraction`. */
  onRefractionChange: (value: number) => void;
}

interface ControlCardState {
  wifiOn: boolean;
  airdropOn: boolean;
  /** The value under the finger while the slider is dragged; the page's refraction follows on release. */
  heldRefraction?: number;
}

/**
 * Control Center card: Wi-Fi and AirDrop tiles over the refraction slider. The card bends by the
 * slider's live position while it is dragged; the rest of the page follows once it settles.
 */
export class ControlCardExhibit extends Exhibit<ControlCardViewModel, ControlCardState> {
  state: ControlCardState = {
    wifiOn: true,
    airdropOn: true,
  };

  protected memoryKey(): string {
    return 'controlCard';
  }

  protected restingState(): Partial<ControlCardState> {
    return { heldRefraction: undefined };
  }

  /** The refraction on display: the finger's during a drag, the page's otherwise. */
  private liveRefraction(): number {
    return this.state.heldRefraction ?? this.viewModel.refraction;
  }

  private onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn });
  };

  private onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn });
  };

  private onSliderChange = (value: number): void => {
    this.setState({ heldRefraction: value });
  };

  private onSliderCommit = (value: number): void => {
    this.viewModel.onRefractionChange(value);
    this.setState({ heldRefraction: undefined });
  };

  /** Moves to the nearest step below (`direction` -1) or above (1) the current value, if there is one. */
  private stepSlider(direction: -1 | 1): void {
    const current = this.viewModel.refraction;
    const next =
      direction > 0
        ? STEP_RATIOS.find(step => step > current + STEP_TOLERANCE)
        : [...STEP_RATIOS].reverse().find(step => step < current - STEP_TOLERANCE);
    if (next !== undefined) {
      this.animate(GlassMotion.select, () => this.viewModel.onRefractionChange(next));
    }
  }

  private onStepDown = (): void => this.stepSlider(-1);
  private onStepUp = (): void => this.stepSlider(1);

  onRender(): void {
    const s = this.state;
    const refraction = this.liveRefraction();
    const { theme, isLight, primaryText, subText, cardTint, activeMaterial, cardBlur } = this.viewModel.t;
    <LiquidGlass
      {...GlassMaterials.panel}
      width="100%"
      height={188}
      marginBottom={10}
      borderRadius={CARD_RADIUS}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={refractStrengthFor(refraction)}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={CARD_PADDING}
    >
      <view flexDirection="row" height={78} marginBottom={8}>
        <GlassPlatter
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
            backgroundColor={s.wifiOn ? theme.accent : 'rgba(255,255,255,0.28)'}
            justifyContent="center"
            alignItems="center"
            marginBottom={6}
          >
            <GlassIcon name="wifi" size={18} color={s.wifiOn ? theme.onAccent : '#FFFFFF'} />
          </view>
          <label value="Wi-Fi" font={systemBoldFont(14)} color={primaryText} height={18} />
          <label value={s.wifiOn ? 'Tahoe-5G' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
        </GlassPlatter>
        <GlassPlatter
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
            <GlassIcon name="target" size={18} color="#FFFFFF" />
          </view>
          <label value="AirDrop" font={systemBoldFont(14)} color={primaryText} height={18} />
          <label value={s.airdropOn ? '仅限联系人' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
        </GlassPlatter>
      </view>

      <label
        value={`液态折射强度 · ${Math.round(refraction * 100)}%`}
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
          accessibilityLabel="减弱折射"
          onTap={this.onStepDown}
        >
          <GlassIcon name="minus" size={20} color={primaryText} />
        </GlassPressable>

        <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}>
          <GlassSlider
            value={refraction}
            onChange={this.onSliderChange}
            onCommit={this.onSliderCommit}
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
          accessibilityLabel="增强折射"
          onTap={this.onStepUp}
        >
          <GlassIcon name="plus" size={20} color={primaryText} />
        </GlassPressable>
      </view>
    </LiquidGlass>;
  }
}
