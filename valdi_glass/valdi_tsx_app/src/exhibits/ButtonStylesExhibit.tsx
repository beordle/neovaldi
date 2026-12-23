import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

export interface ButtonStylesViewModel extends ExhibitViewModel {
  /** Status line under the title; the other exhibits on the page write to it too. */
  actionToast: string;
  showActionToast: (message: string) => void;
}

interface ButtonStylesState {
  glassBtnPress: boolean;
  prominentPress: boolean;
}

/** The `.glass` and `.glassProminent` button styles: each squashes and brightens under the finger. */
export class ButtonStylesExhibit extends Exhibit<ButtonStylesViewModel, ButtonStylesState> {
  state: ButtonStylesState = { glassBtnPress: false, prominentPress: false };

  protected memoryKey(): string {
    return 'buttonStyles';
  }

  protected restingState(): Partial<ButtonStylesState> {
    return { glassBtnPress: false, prominentPress: false };
  }

  private onGlassPressStart = (): void => this.animateSpring({ glassBtnPress: true }, GlassMotion.select);
  private onGlassPressEnd = (): void => this.animateSpring({ glassBtnPress: false }, GlassMotion.bouncy);
  private onGlassTap = (): void => this.viewModel.showActionToast('已触发 .glass 轻盈液态按钮！');

  private onProminentPressStart = (): void => this.animateSpring({ prominentPress: true }, GlassMotion.select);
  private onProminentPressEnd = (): void => this.animateSpring({ prominentPress: false }, GlassMotion.bouncy);
  private onProminentTap = (): void => this.viewModel.showActionToast('已触发 .glassProminent 高亮主按钮！');

  onRender(): void {
    const s = this.state;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <ExhibitCard
      material="panel"
      width="100%"
      height={138}
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <label {...type.title} value="GlassButtonStyle · .glass / .glassProminent" color={primaryText} marginBottom={4} />
      <label {...type.caption} value={this.viewModel.actionToast} color={secondaryText} marginBottom={14} />
      <view flexDirection="row" alignItems="center" height={48}>
        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={s.glassBtnPress ? 44 : 48}
          marginRight={spacing.gap}
          borderRadius={24}
          glassBlurRadius={1.1}
          glassTint={theme.controlFill}
          bevelWidth={8}
          refractStrength={s.glassBtnPress ? 18 : 8}
          rimIntensity={0.82}
          edrSpecularGain={s.glassBtnPress ? 2.6 : 1.35}
          glassMaterial={activeMaterial}
          justifyContent="center"
          alignItems="center"
          onTouchStart={this.onGlassPressStart}
          onTouchEnd={this.onGlassPressEnd}
          onTap={this.onGlassTap}
        >
          <label {...type.title} value=".glass 按钮" textAlign="center" color={primaryText} width={120} />
        </LiquidGlass>
        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={s.prominentPress ? 44 : 48}
          borderRadius={24}
          glassBlurRadius={1.0}
          glassTint={theme.accentTint}
          bevelWidth={8}
          refractStrength={s.prominentPress ? 20 : 9}
          rimIntensity={0.85}
          edrSpecularGain={s.prominentPress ? 2.7 : 1.45}
          glassMaterial={activeMaterial}
          justifyContent="center"
          alignItems="center"
          onTouchStart={this.onProminentPressStart}
          onTouchEnd={this.onProminentPressEnd}
          onTap={this.onProminentTap}
        >
          <label {...type.title} value=".glassProminent" textAlign="center" color={theme.onAccentTint} width={140} />
        </LiquidGlass>
      </view>
    </ExhibitCard>;
  }
}
