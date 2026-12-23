import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS } from '../theme/tokens';
import { Exhibit, ExhibitViewModel } from './Exhibit';

export interface ProgressViewModel extends ExhibitViewModel {
  /** Swatch the card and its bar are tinted with until the progress completes. */
  colorIdx: number;
}

interface ProgressState {
  progressVal: number; // 0..1
}

/** Progress capsule tinted by the selected swatch; turns green when it completes. */
export class ProgressExhibit extends Exhibit<ProgressViewModel, ProgressState> {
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
    const { liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    const swatch = SWATCH_COLORS[this.viewModel.colorIdx];
    const done = progressVal >= 0.99;
    <LiquidGlass
      {...GlassMaterials.row}
      width="100%"
      height={94}
      marginBottom={8}
      borderRadius={22}
      glassBlurRadius={cardBlur}
      glassTint={done ? 'rgba(48,209,88,0.34)' : swatch.tint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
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
    </LiquidGlass>;
  }
}
