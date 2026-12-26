import { FluidGradient } from 'glass_kit/src/GlassEffects.generated';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing, type } = GLASS_METRICS;

const PICTURE_HEIGHT = 170;
const LENS_SIZE = 92;

interface FluidGradientState {
  playing: boolean;
  distortion: number; // 0..1
}

/** An effect package, `effects/fluid_gradient`, with a lens on it that bends it. It moves when asked to. */
export class FluidGradientExhibit extends Exhibit<ExhibitViewModel, FluidGradientState> {
  state: FluidGradientState = { playing: false, distortion: 0.8 };

  protected memoryKey(): string {
    return 'fluidGradient';
  }

  private onTogglePlaying = (): void => {
    this.setState({ playing: !this.state.playing });
  };

  private onDistortionChange = (distortion: number): void => {
    this.setState({ distortion });
  };

  onRender(): void {
    const { playing, distortion } = this.state;
    const { primaryText } = this.themeSource.resolve();
    <ExhibitCard material="card" width="100%" marginTop={spacing.cardGap} flexDirection="column">
      <view flexDirection="row" justifyContent="space-between" alignItems="center" marginBottom={spacing.gap}>
        <label {...type.title} value="Effect · 流体渐变" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <GlassPillButton label={playing ? '暂停' : '播放'} onTap={this.onTogglePlaying} />
      </view>
      <FluidGradient
        width="100%"
        height={PICTURE_HEIGHT}
        borderRadius={radius.tile}
        marginBottom={spacing.gap}
        justifyContent="center"
        alignItems="center"
        speed={playing ? 1 : 0}
        distortion={distortion}
      >
        <LiquidGlass
          width={LENS_SIZE}
          height={LENS_SIZE}
          borderRadius={LENS_SIZE / 2}
          glassMode="lens"
          glassBlurRadius={0}
          refractStrength={26}
        />
      </FluidGradient>
      <GlassSlider value={distortion} onChange={this.onDistortionChange} accessibilityLabel="流动扭曲" />
    </ExhibitCard>;
  }
}
