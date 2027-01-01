import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassSidebar } from 'glass_kit/src/GlassSidebar';
import { GlassSidebarSection } from 'glass_kit/src/GlassSidebarLayout';
import { GlassTooltip } from 'glass_kit/src/GlassTooltip';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { SpecimenCase, SpecimenNote, SpecimenRow, noteHeight, rowsHeight } from './Specimen';

const { height, spacing } = GLASS_METRICS;

// --- GlassSidebar ---

const SECTIONS: readonly GlassSidebarSection[] = [
  {
    id: 'mail',
    items: [
      { id: 'inbox', label: '收件箱', icon: 'mail', badge: '12' },
      { id: 'starred', label: '星标', icon: 'star' },
      { id: 'sent', label: '已发送', icon: 'send' },
    ],
  },
  {
    id: 'folders',
    title: '文件夹',
    foldable: true,
    items: [
      { id: 'work', label: '工作', icon: 'folder', badge: '3' },
      { id: 'archive', label: '归档', icon: 'archive', enabled: false },
    ],
  },
];

export const GLASS_SIDEBAR_SPECIMEN_HEIGHT = GLASS_METRICS.space(82);

/** One sidebar, open or a rail of icons: the button under its list changes it from the one to the other. */
export class GlassSidebarSpecimen extends StatefulComponent<{}, { selected: string; collapsed: boolean }> {
  state = { selected: 'inbox', collapsed: false };

  private onSelect = (selected: string): void => {
    this.setState({ selected });
  };

  private onCollapse = (): void => {
    this.animate(GlassMotion.settle, () => this.setState({ collapsed: !this.state.collapsed }));
  };

  onRender(): void {
    const { selected, collapsed } = this.state;
    const label = collapsed ? '展开侧边栏' : '收起侧边栏';
    <layout flexDirection="row" width="100%" height={GLASS_SIDEBAR_SPECIMEN_HEIGHT}>
      <GlassSidebar sections={SECTIONS} selectedId={selected} onSelect={this.onSelect} collapsed={collapsed} accessibilityLabel="目录样品：侧边栏">
        <slotted slot="footer">
          <GlassTooltip text={label} side="trailing" alignSelf="flex-start" marginTop={spacing.gap}>
            <GlassIconButton icon="sidebar" size={height.menuRow} onTap={this.onCollapse} accessibilityLabel={label} />
          </GlassTooltip>
        </slotted>
      </GlassSidebar>
    </layout>;
  }
}


// --- GlassTooltip ---

const ROW = height.control;

export const GLASS_TOOLTIP_SPECIMEN_HEIGHT = rowsHeight(ROW, ROW);

/** Every side, a shortcut, a control out of use, and a text of more than one line. */
export class GlassTooltipSpecimen extends Component {
  private ignore = (): void => {};

  onRender(): void {
    <SpecimenRow height={ROW}>
      <SpecimenCase caption="side：鼠标停住，或手指长按" height={ROW} last={true}>
        <layout flexDirection="row">
          <GlassTooltip text="在上面" marginRight={spacing.gap}>
            <GlassIconButton icon="arrowUp" onTap={this.ignore} accessibilityLabel="目录样品：提示在上面" />
          </GlassTooltip>
          <GlassTooltip text="在下面" side="bottom" marginRight={spacing.gap}>
            <GlassIconButton icon="arrowDown" onTap={this.ignore} accessibilityLabel="目录样品：提示在下面" />
          </GlassTooltip>
          <GlassTooltip text="在前面" side="leading" marginRight={spacing.gap}>
            <GlassIconButton icon="arrowLeft" onTap={this.ignore} accessibilityLabel="目录样品：提示在前面" />
          </GlassTooltip>
          <GlassTooltip text="在后面" side="trailing">
            <GlassIconButton icon="arrowRight" onTap={this.ignore} accessibilityLabel="目录样品：提示在后面" />
          </GlassTooltip>
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={ROW} last={true}>
      <SpecimenCase caption="shortcut" height={ROW} align="flex-start">
        <GlassTooltip text="搜索命令" shortcut="⌘K">
          <GlassPillButton label="命令" onTap={this.ignore} accessibilityLabel="目录样品：带快捷键的提示" />
        </GlassTooltip>
      </SpecimenCase>
      <SpecimenCase caption="停用的控件" height={ROW} align="flex-start">
        <GlassTooltip text="先选中一封邮件">
          <GlassPillButton label="归档" enabled={false} onTap={this.ignore} accessibilityLabel="目录样品：停用控件的提示" />
        </GlassTooltip>
      </SpecimenCase>
      <SpecimenCase caption="换行" height={ROW} align="flex-start" last={true}>
        <GlassTooltip text="删除后三十天内还能在“最近删除”里找回，过期后会从所有设备上清除。">
          <GlassPillButton label="删除" role="destructive" onTap={this.ignore} accessibilityLabel="目录样品：换行的提示" />
        </GlassTooltip>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassTooltipHost ---

const HOST_NOTE = ['这里没有样品：整个应用只挂一个，在根上，', '盖在所有浮层之上，不接触摸。', '上面 GlassTooltip 的每一句都由它显示。'];

export const GLASS_TOOLTIP_HOST_SPECIMEN_HEIGHT = noteHeight(HOST_NOTE.length);

/** The app's one host shows what the specimen above it says. */
export class GlassTooltipHostSpecimen extends Component {
  onRender(): void {
    <SpecimenNote lines={HOST_NOTE} />;
  }
}
