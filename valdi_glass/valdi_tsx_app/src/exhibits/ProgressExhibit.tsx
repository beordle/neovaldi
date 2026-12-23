import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { bar, spacing, type } = GLASS_METRICS;

const HEADER_HEIGHT = type.title.height + type.caption.height;

interface ProgressState {
  progressVal: number; // 0..1
}

/** Progress capsule filled with the accent; it turns to the positive colour when it completes. */
export class ProgressExhibit extends Exhibit<ExhibitViewModel, ProgressState> {
  state: ProgressState = { progressVal: 0.45 };

  protected memoryKey(): string {
    return 'progress';
  }

  private onAdvance = (): void => {
    this.animateSpring({ progressVal: Math.min(1, this.state.progressVal + 0.25) });
  };

  private onReset = (): void => {
    this.animateSpring({ progressVal: 0.2 });
  };

  onRender(): void {
    const { progressVal } = this.state;
    const { primaryText, secondaryText, trackFill, accent, positive, positiveText } = this.themeSource.resolve();
    const done = progressVal >= 0.99;
    <ExhibitCard
      material="row"
      width="100%"
      marginBottom={spacing.gap}
      flexDirection="column"
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={HEADER_HEIGHT} marginBottom={spacing.cardPadding}>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={HEADER_HEIGHT} marginRight={spacing.gap}>
          <label {...type.title} value="ProgressView · 液态进度" color={primaryText} />
          <layout flexDirection="row" alignItems="center" height={type.caption.height}>
            <label {...type.caption} value={done ? '着色器管线已就绪' : `实时同步主色 · ${Math.round(progressVal * 100)}%`} color={secondaryText} />
            {done ? <GlassIcon name="check" size={13} color={positiveText} marginLeft={3} /> : undefined}
          </layout>
        </view>
        <view flexDirection="row" alignItems="center">
          <GlassPillButton label="+25%" marginRight={spacing.rowGap} onTap={this.onAdvance} />
          <GlassPillButton label="重置" onTap={this.onReset} />
        </view>
      </view>
      <view width="100%" height={bar.gauge} borderRadius={pillRadius(bar.gauge)} backgroundColor={trackFill}>
        <OpticalView
          width={`${Math.max(4, Math.round(progressVal * 100))}%`}
          height={bar.gauge}
          borderRadius={pillRadius(bar.gauge)}
          backgroundColor={done ? positive : accent}
        />
      </view>
    </ExhibitCard>;
  }
}
