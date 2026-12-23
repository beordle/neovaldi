import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MenuRow, MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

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
    const { panelTint, primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="bottom" scrimColor={MODAL_SCRIM} edgeInset={24 + bottomInset}>
      <LiquidGlass
        {...GlassMaterials.sheet}
        width="92%"
        height={208}
        marginBottom={10}
        borderRadius={28}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={12}
      >
        <label value="Liquid Glass 渲染操作" font={systemFont(12)} textAlign="center" color={secondaryText} width="100%" height={20} marginBottom={8} />
        {this.actions.forEach((act, ai) => {
          <GlassPlatter
            width="100%"
            height={48}
            borderRadius={16}
            marginBottom={ai < 2 ? 6 : 0}
            justifyContent="center"
            alignItems="center"
            onTap={act.onTap}
          >
            <label value={act.title} font={systemBoldFont(15)} textAlign="center" color={act.role ? theme[act.role] : primaryText} width={260} height={20} />
          </GlassPlatter>;
        })}
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.menu}
        width="92%"
        height={54}
        borderRadius={27}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        onTap={onDismiss}
      >
        <label value="取消" font={systemBoldFont(16)} textAlign="center" color={theme.accentText} width={120} height={22} />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
