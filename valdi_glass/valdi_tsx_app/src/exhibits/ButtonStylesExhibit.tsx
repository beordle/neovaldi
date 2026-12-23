import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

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
    const { theme, isLight, primaryText, subText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    <LiquidGlass
      {...GlassMaterials.panel}
      width="100%"
      height={138}
      marginBottom={14}
      borderRadius={26}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={16}
    >
      <label value="GlassButtonStyle · .glass / .glassProminent" font={systemBoldFont(14)} color={primaryText} height={20} marginBottom={4} />
      <label value={this.viewModel.actionToast} font={systemFont(11)} color={subText} height={16} marginBottom={14} />
      <view flexDirection="row" alignItems="center" height={48}>
        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={s.glassBtnPress ? 44 : 48}
          marginRight={10}
          borderRadius={24}
          glassBlurRadius={1.1}
          glassTint={isLight ? 'rgba(255,255,255,0.56)' : 'rgba(255,255,255,0.16)'}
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
          <label value=".glass 按钮" font={systemBoldFont(14)} textAlign="center" color={primaryText} width={120} height={20} />
        </LiquidGlass>
        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={s.prominentPress ? 44 : 48}
          borderRadius={24}
          glassBlurRadius={1.0}
          glassTint={withAlpha(theme.accent, 0.52)}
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
          <label value=".glassProminent" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={140} height={20} />
        </LiquidGlass>
      </view>
    </LiquidGlass>;
  }
}
