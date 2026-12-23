import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ThemeTokens } from '../theme/tokens';

export interface ModalTriggersViewModel {
  t: ThemeTokens;
  onOpenActionSheet: () => void;
  onOpenPreviewMenu: () => void;
  onOpenNavDetail: () => void;
}

/** Three cards opening the action sheet, the context menu with preview, and the pushed detail page. */
export class ModalTriggersExhibit extends Component<ModalTriggersViewModel> {
  onRender(): void {
    const { primaryText, subText, cardTint, activeMaterial, cardBlur } = this.viewModel.t;
    <view flexDirection="row" height={68}>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={8}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint={cardTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={10}
        onTap={this.viewModel.onOpenActionSheet}
      >
        <label value="操作表" font={systemBoldFont(13)} color={primaryText} height={18} />
        <label value="ActionSheet" font={systemFont(10)} color={subText} height={14} />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={8}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint="rgba(175,82,222,0.42)"
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={10}
        onTap={this.viewModel.onOpenPreviewMenu}
      >
        <label value="聚焦菜单" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
        <label value="ContextMenu" font={systemFont(10)} color="rgba(255,255,255,0.86)" height={14} />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.tile}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        borderRadius={20}
        glassBlurRadius={cardBlur}
        glassTint="rgba(255,149,0,0.42)"
        glassMaterial={activeMaterial}
        flexDirection="column"
        justifyContent="center"
        padding={10}
        onTap={this.viewModel.onOpenNavDetail}
      >
        <label value="导航推入" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
        <layout flexDirection="row" alignItems="center" height={14}>
          <label value="NavStack" font={systemFont(10)} color="rgba(255,255,255,0.86)" height={14} />
          <GlassIcon name="chevronRight" size={10} color="rgba(255,255,255,0.86)" marginLeft={1} />
        </layout>
      </LiquidGlass>
    </view>;
  }
}
