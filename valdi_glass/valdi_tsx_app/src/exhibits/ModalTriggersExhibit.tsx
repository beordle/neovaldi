import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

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
    <view flexDirection="row" height={height.tile}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        marginRight={spacing.gap}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenActionSheet}
      >
        <label {...type.title} value="操作表" color={primaryText} />
        <label {...type.caption} value="ActionSheet" color={secondaryText} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        marginRight={spacing.gap}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenPreviewMenu}
      >
        <label {...type.title} value="聚焦菜单" color={primaryText} />
        <label {...type.caption} value="ContextMenu" color={secondaryText} />
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenNavDetail}
      >
        <label {...type.title} value="导航推入" color={primaryText} />
        <layout flexDirection="row" alignItems="center" height={type.caption.height}>
          <label {...type.caption} value="NavStack" color={secondaryText} />
          <GlassIcon name="chevronRight" size={10} color={secondaryText} marginLeft={1} />
        </layout>
      </ExhibitCard>
    </view>;
  }
}
