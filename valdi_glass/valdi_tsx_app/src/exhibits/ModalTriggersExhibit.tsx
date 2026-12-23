import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ExhibitCard } from './ExhibitCard';

export interface ModalTriggersViewModel {
  onOpenActionSheet: () => void;
  onOpenPreviewMenu: () => void;
  onOpenNavDetail: () => void;
}

/** Three cards opening the action sheet, the context menu with preview, and the pushed detail page. */
export class ModalTriggersExhibit extends Component<ModalTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { primaryText, secondaryText } = this.themeSource.resolve();
    <view flexDirection="row" height={68}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={8}
        borderRadius={20}
        flexDirection="column"
        justifyContent="center"
        padding={10}
        onTap={this.viewModel.onOpenActionSheet}
      >
        <label value="操作表" font={systemBoldFont(13)} color={primaryText} height={18} />
        <label value="ActionSheet" font={systemFont(10)} color={secondaryText} height={14} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        marginRight={8}
        borderRadius={20}
        glassTint="rgba(175,82,222,0.42)"
        flexDirection="column"
        justifyContent="center"
        padding={10}
        onTap={this.viewModel.onOpenPreviewMenu}
      >
        <label value="聚焦菜单" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
        <label value="ContextMenu" font={systemFont(10)} color="rgba(255,255,255,0.86)" height={14} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={68}
        borderRadius={20}
        glassTint="rgba(255,149,0,0.42)"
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
      </ExhibitCard>
    </view>;
  }
}
