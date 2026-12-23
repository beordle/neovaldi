import { GlassAction } from 'glass_kit/src/GlassAction';
import { GlassActionSheet } from 'glass_kit/src/GlassActionSheet';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

/** Index in `GLASS_MATERIALS` of the material the sheet's second action switches to. */
const CRYSTAL_MATERIAL = 1;

export interface ActionSheetViewModel extends OverlayViewModel {
  bottomInset: number;
  /** What the export action does. */
  onExport: () => void;
  /** Dismisses the overlay and puts every optical setting back to its default. */
  onResetOptics: () => void;
}

/** The gallery's action sheet: the kit's, with three actions on the page's optics. */
export class ActionSheetOverlay extends PresentedOverlay<ActionSheetViewModel> {
  private readonly actions: GlassAction[] = [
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
    <GlassActionSheet
      open={open}
      onDismiss={onDismiss}
      title="Liquid Glass 渲染操作"
      actions={this.actions}
      cancelLabel="取消"
      bottomInset={bottomInset}
      glassMaterial={this.opticsSource.resolve().activeMaterial}
    />;
  }
}
