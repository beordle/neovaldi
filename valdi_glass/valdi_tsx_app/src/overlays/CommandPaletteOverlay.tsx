import { GlassAppearance } from 'glass_kit/src/GlassAppearance';
import { GlassCommandPalette } from 'glass_kit/src/GlassCommandPalette';
import { GlassCommand } from 'glass_kit/src/GlassCommands';
import { GALLERY_THEMES } from '../theme/themes';
import { OverlayId } from './OverlayId';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

/** The pages of the phone's layout, in the order of its dock. */
const PAGE_TITLES = ['控制中心', '控件', '弹窗', '列表', '互动'];
const PAGE_KEYWORDS = ['control center', 'controls', 'modals', 'list', 'interactive'];

const PRESENTED: Array<{ id: OverlayId; title: string; keywords: string[] }> = [
  { id: 'alert', title: '打开提示框', keywords: ['alert', 'dialog'] },
  { id: 'actionSheet', title: '打开操作列表', keywords: ['action sheet'] },
  { id: 'sheet', title: '打开材质面板', keywords: ['sheet', 'material'] },
  { id: 'datePicker', title: '打开日历', keywords: ['calendar', 'date picker'] },
  { id: 'navDetail', title: '打开推入页', keywords: ['push', 'detail'] },
];

const APPEARANCES: Array<{ appearance: GlassAppearance; title: string; keywords: string[] }> = [
  { appearance: 'system', title: '外观：跟随系统', keywords: ['system', 'auto'] },
  { appearance: 'light', title: '外观：浅色', keywords: ['light', 'day'] },
  { appearance: 'dark', title: '外观：深色', keywords: ['dark', 'night'] },
];

export interface CommandPaletteOverlayViewModel extends OverlayViewModel {
  /** Whether the layout has the dock and its pages. */
  docked: boolean;
  /** The space the palette keeps to the top and the bottom of the screen. */
  top: number;
  bottom: number;
  onSelectTheme: (index: number) => void;
  onChangeAppearance: (appearance: GlassAppearance) => void;
  /** Goes to a page itself, out of whatever that tab shows in its place. */
  onGoToPage: (index: number) => void;
  onPresent: (overlay: OverlayId) => void;
  onToggleBanner: () => void;
}

/** The kit's command palette, over what the gallery itself can do. */
export class CommandPaletteOverlay extends PresentedOverlay<CommandPaletteOverlayViewModel> {
  private commands: readonly GlassCommand[] = [];
  private commandsDocked?: boolean;

  /** One list for as long as the layout stays, so that the palette does not rank it again for nothing. */
  private commandsFor(docked: boolean): readonly GlassCommand[] {
    if (this.commandsDocked !== docked) {
      this.commandsDocked = docked;
      // The wide layout shows everything on one page.
      const pages = (docked ? PAGE_TITLES : []).map((title, index): GlassCommand => ({
        id: `page${index}`,
        title: `前往${title}`,
        group: '页面',
        icon: 'grid',
        keywords: ['go', PAGE_KEYWORDS[index]],
        onRun: () => this.viewModel.onGoToPage(index),
      }));
      const themes = GALLERY_THEMES.map((theme, index): GlassCommand => ({
        id: `theme${index}`,
        title: `主题：${theme.shortLabel}`,
        group: '主题',
        icon: 'contrast',
        detail: theme.label,
        keywords: ['theme', theme.label],
        onRun: () => this.viewModel.onSelectTheme(index),
      }));
      const appearances = APPEARANCES.map(({ appearance, title, keywords }): GlassCommand => ({
        id: `appearance-${appearance}`,
        title,
        group: '主题',
        icon: 'moon',
        keywords: ['appearance', ...keywords],
        onRun: () => this.viewModel.onChangeAppearance(appearance),
      }));
      const surfaces = PRESENTED.map(({ id, title, keywords }): GlassCommand => ({
        id,
        title,
        group: '浮层',
        icon: 'layers',
        keywords: ['open', ...keywords],
        onRun: () => this.viewModel.onPresent(id),
      }));
      const banner: GlassCommand = {
        id: 'banner',
        title: '落下或收起横幅',
        group: '浮层',
        icon: 'layers',
        keywords: ['banner'],
        onRun: () => this.viewModel.onToggleBanner(),
      };
      this.commands = [...pages, ...themes, ...appearances, ...surfaces, banner];
    }
    return this.commands;
  }

  onRender(): void {
    const { open, onDismiss, docked, top, bottom } = this.viewModel;
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassCommandPalette
      open={open}
      onDismiss={onDismiss}
      commands={this.commandsFor(docked)}
      placeholder="搜索命令"
      emptyMessage="没有这样的命令"
      top={top}
      bottom={bottom}
      glassMaterial={activeMaterial}
    />;
  }
}
