import { GlassAction } from 'glass_kit/src/GlassAction';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { height, radius, spacing } = GLASS_METRICS;

const ROW_COUNT = 4;
export const POPOVER_MENU_WIDTH = 216;
export const POPOVER_MENU_HEIGHT = spacing.menuPadding * 2 + height.menuRow * ROW_COUNT + spacing.rowGap * (ROW_COUNT - 1);

/**
 * How far below the top of the page content the menu hangs when it has no anchor to hang from:
 * where the card that opens it sits on the controls page.
 */
export const POPOVER_MENU_PAGE_OFFSET = 314;

export interface PopoverMenuViewModel extends OverlayViewModel {
  /** Left and top edge of the menu, which hangs from the card that opens it. */
  left: number;
  top: number;
  /** Whether that place was found from where the card was when the menu was presented. */
  anchored: boolean;
  onSelectTheme: (index: number) => void;
  onOpenMaterialSheet: () => void;
}

/** Popover menu anchored under the card that opens it. */
export class PopoverMenuOverlay extends PresentedOverlay<PopoverMenuViewModel> {
  private readonly rows: GlassAction[] = [
    { icon: 'sparkle', title: '切换至极光主题', onTap: () => this.selectTheme(0) },
    { icon: 'moon',    title: '切换至经典主题', onTap: () => this.selectTheme(1) },
    { icon: 'layers',  title: '打开材质实验室', onTap: () => this.viewModel.onOpenMaterialSheet() },
    { icon: 'close',   title: '关闭浮层菜单', role: 'destructive', onTap: () => this.viewModel.onDismiss() },
  ];

  private selectTheme(index: number): void {
    this.viewModel.onSelectTheme(index);
    this.viewModel.onDismiss();
  }

  onRender(): void {
    const { open, left, top, anchored, onDismiss } = this.viewModel;
    const { panelTint } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="free" anchored={anchored}>
      <LiquidGlass
        {...GlassMaterials.sheet}
        position="absolute"
        left={left}
        top={top}
        width={POPOVER_MENU_WIDTH}
        height={POPOVER_MENU_HEIGHT}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        {this.rows.forEach((row, ri) => {
          <GlassMenuRow
            icon={row.icon}
            title={row.title}
            role={row.role}
            divided={ri < ROW_COUNT - 1}
            marginBottom={ri < ROW_COUNT - 1 ? spacing.rowGap : 0}
            onTap={row.onTap}
          />;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
