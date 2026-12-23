import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

interface ProgressState {
  progressVal: number; // 0..1
}

/** Progress capsule tinted by the selected swatch; turns green when it completes. */
export class ProgressExhibit extends Exhibit<ExhibitViewModel, ProgressState> {
  state: ProgressState = { progressVal: 0.45 };

  private readonly swatchSource = new SwatchSource(this);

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
    const swatch = SWATCH_COLORS[this.swatchSource.resolve()];
    const done = progressVal >= 0.99;
    <ExhibitCard
      material="row"
      width="100%"
      height={94}
      marginBottom={8}
      borderRadius={22}
      glassTint={done ? 'rgba(48,209,88,0.34)' : swatch.tint}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={32} marginBottom={12}>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={32}>
          <label value="ProgressView · 液态进度" font={systemBoldFont(14)} color="#FFFFFF" height={18} />
          <layout flexDirection="row" alignItems="center" height={14}>
            <label value={done ? '着色器管线已就绪' : `实时同步主色 · ${Math.round(progressVal * 100)}%`} font={systemFont(11)} color="rgba(255,255,255,0.88)" height={14} />
            {done ? <GlassIcon name="check" size={13} color="rgba(255,255,255,0.88)" marginLeft={3} /> : undefined}
          </layout>
        </view>
        <view flexDirection="row" alignItems="center" height={30}>
          <GlassPressable
            width={54}
            height={28}
            borderRadius={14}
            backgroundColor="rgba(255,255,255,0.24)"
            justifyContent="center"
            alignItems="center"
            marginRight={6}
            onTap={this.onAdvance}
          >
            <label value="+25%" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={46} height={16} />
          </GlassPressable>
          <GlassPressable
            width={46}
            height={28}
            borderRadius={14}
            backgroundColor="rgba(0,0,0,0.22)"
            justifyContent="center"
            alignItems="center"
            onTap={this.onReset}
          >
            <label value="重置" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={38} height={16} />
          </GlassPressable>
        </view>
      </view>
      <view width="100%" height={12} borderRadius={6} backgroundColor="rgba(0,0,0,0.22)">
        <OpticalView
          width={`${Math.max(4, Math.round(progressVal * 100))}%`}
          height={12}
          borderRadius={6}
          backgroundColor="#FFFFFF"
          backgroundColorEnd={done ? '#30D158' : swatch.hex}
          gradAngle={0}
        />
      </view>
    </ExhibitCard>;
  }
}
