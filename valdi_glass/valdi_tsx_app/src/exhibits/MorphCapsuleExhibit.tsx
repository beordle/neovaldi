import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

export interface MorphCapsuleViewModel extends ExhibitViewModel {
  showActionToast: (message: string) => void;
  onToggleSheet: () => void;
}

interface MorphCapsuleState {
  toolbarExpanded: boolean;
}

/** A round button that grows into a toolbar and back, the way a matched glass effect morphs. */
export class MorphCapsuleExhibit extends Exhibit<MorphCapsuleViewModel, MorphCapsuleState> {
  state: MorphCapsuleState = { toolbarExpanded: false };

  protected memoryKey(): string {
    return 'morphCapsule';
  }

  private onToggle = (): void => {
    const expanded = !this.state.toolbarExpanded;
    this.animateSpring({ toolbarExpanded: expanded });
    this.viewModel.showActionToast(expanded ? '灵动胶囊已展开 (matchedGeometry)' : '灵动胶囊已收起');
  };

  private onTapAurora = (): void => this.viewModel.showActionToast('动作：极光脉冲');
  private onTapAirdrop = (): void => this.viewModel.showActionToast('动作：隔空投送');

  onRender(): void {
    const s = this.state;
    const { isLight, primaryText, subText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    <LiquidGlass
      {...GlassMaterials.panel}
      width="100%"
      height={146}
      marginBottom={14}
      borderRadius={26}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={16}
    >
      <label value="glassEffectID · 灵动变形胶囊 (Icon ↔ Toolbar)" font={systemBoldFont(14)} color={primaryText} height={20} marginBottom={4} />
      <label value="点击左侧圆形按钮，C++ AppleSpring 丝滑展开为工具栏" font={systemFont(11)} color={subText} height={16} marginBottom={14} />
      <view flexDirection="row" alignItems="center" height={56}>
        <LiquidGlass
          width={s.toolbarExpanded ? 290 : 54}
          flexShrink={1}
          height={54}
          borderRadius={27}
          glassBlurRadius={1.0}
          glassTint={isLight ? 'rgba(255,255,255,0.55)' : 'rgba(255,255,255,0.22)'}
          bevelWidth={16}
          refractStrength={16}
          edrSpecularGain={s.toolbarExpanded ? 1.85 : 1.5}
          glassMaterial={activeMaterial}
          flexDirection="row"
          alignItems="center"
          paddingLeft={14}
          paddingRight={14}
          onTap={this.onToggle}
        >
          <GlassIcon name={s.toolbarExpanded ? 'close' : 'plus'} size={22} color={primaryText} marginLeft={2} marginRight={2} />
          {s.toolbarExpanded ? (
            <view flexDirection="row" alignItems="center" marginLeft={14} flexGrow={1} flexShrink={1} flexBasis={0} height={40}>
              <GlassPressable flexGrow={1} flexShrink={1} flexBasis={0} height={34} borderRadius={17} backgroundColor="rgba(10,132,255,0.32)" flexDirection="row" justifyContent="center" alignItems="center" marginRight={8} onTap={this.onTapAurora}>
                <GlassIcon name="sparkle" size={14} color={primaryText} marginRight={3} />
                <label value="极光" font={systemBoldFont(12)} color={primaryText} height={16} />
              </GlassPressable>
              <GlassPressable flexGrow={1} flexShrink={1} flexBasis={0} height={34} borderRadius={17} backgroundColor="rgba(48,209,88,0.32)" flexDirection="row" justifyContent="center" alignItems="center" marginRight={8} onTap={this.onTapAirdrop}>
                <GlassIcon name="target" size={14} color={primaryText} marginRight={3} />
                <label value="投送" font={systemBoldFont(12)} color={primaryText} height={16} />
              </GlassPressable>
              <GlassPressable flexGrow={1} flexShrink={1} flexBasis={0} height={34} borderRadius={17} backgroundColor="rgba(255,159,10,0.36)" flexDirection="row" justifyContent="center" alignItems="center" onTap={this.viewModel.onToggleSheet}>
                <GlassIcon name="layers" size={14} color={primaryText} marginRight={3} />
                <label value="材质" font={systemBoldFont(12)} color={primaryText} height={16} />
              </GlassPressable>
            </view>
          ) : undefined}
        </LiquidGlass>
      </view>
    </LiquidGlass>;
  }
}
