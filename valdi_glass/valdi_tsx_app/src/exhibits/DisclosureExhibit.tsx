import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

interface DisclosureState {
  disclosureOpen: boolean;
}

/** Accordion card that springs open to show two detail rows. */
export class DisclosureExhibit extends Exhibit<ExhibitViewModel, DisclosureState> {
  state: DisclosureState = { disclosureOpen: false };

  protected memoryKey(): string {
    return 'disclosure';
  }

  private onToggle = (): void => {
    this.animateSpring({ disclosureOpen: !this.state.disclosureOpen });
  };

  onRender(): void {
    const open = this.state.disclosureOpen;
    const { isLight, primaryText, subText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    const rowFill = isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)';
    <LiquidGlass
      {...GlassMaterials.row}
      width="100%"
      height={open ? 138 : 56}
      marginBottom={8}
      borderRadius={22}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={16}
      clipToBounds={true}
    >
      <GlassPressable
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        height={32}
        onTap={this.onToggle}
      >
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={32} justifyContent="center">
          <label value="DisclosureGroup · 折叠面板" font={systemBoldFont(14)} color={primaryText} height={19} />
          <label value={open ? '点击收起光学高级参数' : '点击弹簧展开内部选项'} font={systemFont(10)} color={subText} height={14} />
        </view>
        <view
          width={32}
          height={32}
          borderRadius={16}
          backgroundColor={isLight ? 'rgba(0,0,0,0.07)' : 'rgba(255,255,255,0.16)'}
          justifyContent="center"
          alignItems="center"
        >
          <GlassIcon name={open ? 'chevronDown' : 'chevronRight'} size={18} color={primaryText} />
        </view>
      </GlassPressable>
      {open ? (
        <view flexDirection="column" marginTop={12}>
          <view flexDirection="row" justifyContent="space-between" alignItems="center" height={34} borderRadius={12} backgroundColor={rowFill} paddingLeft={12} paddingRight={12} marginBottom={6}>
            <label value="光学色散折射" font={systemFont(12)} color={subText} flexGrow={1} flexShrink={1} flexBasis={0} height={16} />
            <label value="开启 · 3 通道微偏" font={systemBoldFont(12)} textAlign="right" color="#30D158" width={140} height={16} />
          </view>
          <view flexDirection="row" justifyContent="space-between" alignItems="center" height={34} borderRadius={12} backgroundColor={rowFill} paddingLeft={12} paddingRight={12}>
            <label value="TBDR 脏矩形裁剪" font={systemFont(12)} color={subText} flexGrow={1} flexShrink={1} flexBasis={0} height={16} />
            <label value="Vulkan 1.1 · 0 降级" font={systemBoldFont(12)} textAlign="right" color="#5AC8FA" width={140} height={16} />
          </view>
        </view>
      ) : undefined}
    </LiquidGlass>;
  }
}
