import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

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
    const { primaryText, secondaryText, controlTint, platterFill } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <ExhibitCard
      material="panel"
      width="100%"
      height={146}
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <label {...type.title} value="glassEffectID · 灵动变形胶囊 (Icon ↔ Toolbar)" color={primaryText} marginBottom={4} />
      <label {...type.caption} value="点击左侧圆形按钮，C++ AppleSpring 丝滑展开为工具栏" color={secondaryText} marginBottom={14} />
      <view flexDirection="row" alignItems="center" height={56}>
        <LiquidGlass
          width={s.toolbarExpanded ? 290 : 54}
          flexShrink={1}
          height={54}
          borderRadius={pillRadius(54)}
          glassBlurRadius={1.0}
          glassTint={controlTint}
          bevelWidth={16}
          refractStrength={16}
          edrSpecularGain={s.toolbarExpanded ? 1.85 : 1.5}
          glassMaterial={activeMaterial}
          clipToBounds={true}
          flexDirection="row"
          alignItems="center"
          paddingLeft={14}
          paddingRight={14}
          // Closed, the capsule holds an icon alone; open, the buttons inside it are not its name.
          accessibilityLabel={s.toolbarExpanded ? '收起工具栏' : '展开工具栏'}
          // Open, it holds buttons of its own, which a button's text would otherwise swallow.
          accessibilityNavigation={s.toolbarExpanded ? 'cover' : undefined}
          onTap={this.onToggle}
        >
          {/* The plus turns into the cross that closes the toolbar. */}
          <GlassIcon name="plus" size={22} color={primaryText} marginLeft={2} marginRight={2} rotation={s.toolbarExpanded ? Math.PI / 4 : 0} />
          {/* Mounted even while the capsule is round, so that the buttons fade both ways; the capsule clips them. */}
          <view flexDirection="row" alignItems="center" marginLeft={14} flexGrow={1} flexShrink={1} flexBasis={0} height={40} opacity={s.toolbarExpanded ? 1 : 0} touchEnabled={s.toolbarExpanded} accessibilityNavigation={s.toolbarExpanded ? undefined : 'ignored'}>
            <GlassPillButton label="极光" icon="sparkle" flexGrow={1} flexShrink={1} flexBasis={0} marginRight={spacing.gap} fillColor={platterFill} onTap={this.onTapAurora} />
            <GlassPillButton label="投送" icon="target" flexGrow={1} flexShrink={1} flexBasis={0} marginRight={spacing.gap} fillColor={platterFill} onTap={this.onTapAirdrop} />
            <GlassPillButton label="材质" icon="layers" flexGrow={1} flexShrink={1} flexBasis={0} fillColor={platterFill} onTap={this.viewModel.onToggleSheet} />
          </view>
        </LiquidGlass>
      </view>
    </ExhibitCard>;
  }
}
