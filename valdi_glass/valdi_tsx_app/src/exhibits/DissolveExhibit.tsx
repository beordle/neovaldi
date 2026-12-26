import { Dissolve } from 'glass_kit/src/GlassEffects.generated';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { followHostReducedMotion } from 'glass_kit/src/GlassReducedMotion';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing, type } = GLASS_METRICS;

const PICTURE_HEIGHT = 170;
const DISSOLVE_SECONDS = 1.4;

interface DissolveState {
  progress: number; // 0..1
}

/** An effect package that reads two pictures, `effects/dissolve`: one burns away to show the other. */
export class DissolveExhibit extends Exhibit<ExhibitViewModel, DissolveState> {
  state: DissolveState = { progress: 0 };
  private readonly reducedMotion = followHostReducedMotion();

  protected memoryKey(): string {
    return 'dissolve';
  }

  private onDissolve = (): void => {
    const progress = this.state.progress < 0.5 ? 1 : 0;
    if (this.reducedMotion.current) {
      this.setState({ progress });
      return;
    }
    this.animate({ duration: DISSOLVE_SECONDS, curve: AnimationCurve.EaseInOut, beginFromCurrentState: true }, () => this.setState({ progress }));
  };

  private onProgressChange = (progress: number): void => {
    this.setState({ progress });
  };

  onRender(): void {
    const { progress } = this.state;
    const { primaryText } = this.themeSource.resolve();
    <ExhibitCard material="card" width="100%" marginTop={spacing.cardGap} flexDirection="column">
      <view flexDirection="row" justifyContent="space-between" alignItems="center" marginBottom={spacing.gap}>
        <label {...type.title} value="Effect · 溶解转场" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <GlassPillButton label="溶解" onTap={this.onDissolve} />
      </view>
      <Dissolve
        width="100%"
        height={PICTURE_HEIGHT}
        borderRadius={radius.tile}
        marginBottom={spacing.gap}
        image={SAMPLE_PICTURES[0].url}
        image2={SAMPLE_PICTURES[1].url}
        progress={progress}
      />
      <GlassSlider value={progress} onChange={this.onProgressChange} accessibilityLabel="溶解进度" />
    </ExhibitCard>;
  }
}
