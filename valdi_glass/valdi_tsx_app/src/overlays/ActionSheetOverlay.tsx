import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { MenuRow, MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { radius, spacing, type } = GLASS_METRICS;

/** Index in `GLASS_MATERIALS` of the material the sheet's second action switches to. */
const CRYSTAL_MATERIAL = 1;

export interface ActionSheetViewModel extends OverlayViewModel {
  bottomInset: number;
  /** What the export action does. */
  onExport: () => void;
  /** Dismisses the overlay and puts every optical setting back to its default. */
  onResetOptics: () => void;
}

/** Action sheet rising from the bottom edge, with its cancel pill underneath. */
export class ActionSheetOverlay extends PresentedOverlay<ActionSheetViewModel> {
  private readonly actions: MenuRow[] = [
    {
      title: '导出 4K 无损光学快照',
      role: 'accent',
      onTap: () => this.viewModel.onExport(),
    },
    {
      title: '切换至 Faceted Crystal 晶体',
      onTap: () => {
        this.viewModel.onDismiss();
        this.animate(GlassMotion.dismiss, () => this.opticsSource.store?.selectMaterial(CRYSTAL_MATERIAL));
      },
    },
    {
      title: '重置全部光学参数',
      role: 'destructive',
      onTap: () => this.viewModel.onResetOptics(),
    },
  ];

  onRender(): void {
    const { open, bottomInset, onDismiss } = this.viewModel;
    const theme = this.themeSource.resolve();
    const { panelTint, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="bottom" scrimColor={MODAL_SCRIM} edgeInset={24 + bottomInset}>
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="92%"
        marginBottom={spacing.gap}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        <label {...type.label} value="Liquid Glass 渲染操作" textAlign="center" color={secondaryText} width="100%" marginBottom={spacing.gap} />
        {this.actions.forEach((act, ai) => {
          <GlassMenuRow
            title={act.title}
            role={act.role}
            centered={true}
            divided={ai < this.actions.length - 1}
            marginBottom={ai < this.actions.length - 1 ? spacing.rowGap : 0}
            onTap={act.onTap}
          />;
        })}
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.menu}
        width="92%"
        height={54}
        borderRadius={pillRadius(54)}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        onTap={onDismiss}
      >
        <label {...type.headline} value="取消" textAlign="center" color={theme.accentText} width={120} />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
