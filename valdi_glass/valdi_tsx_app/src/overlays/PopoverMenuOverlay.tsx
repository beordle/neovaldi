import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { MenuRow, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

/**
 * How far below the top of the page content the menu hangs: under the card that opens it, which
 * sits this far down the controls page.
 */
export const POPOVER_MENU_PAGE_OFFSET = 316;

export interface PopoverMenuViewModel extends OverlayViewModel {
  /** Top and right edge of the menu, under the card that opens it. */
  top: number;
  right: number;
  onSelectTheme: (index: number) => void;
  onOpenMaterialSheet: () => void;
}

/** Popover menu anchored under the card that opens it. */
export class PopoverMenuOverlay extends PresentedOverlay<PopoverMenuViewModel> {
  private readonly rows: MenuRow[] = [
    { icon: 'sparkle', title: '切换至极光主题', onTap: () => this.selectTheme(0) },
    { icon: 'moon',    title: '切换至暗夜主题', onTap: () => this.selectTheme(1) },
    { icon: 'layers',  title: '打开材质实验室', onTap: () => this.viewModel.onOpenMaterialSheet() },
    { icon: 'close',   title: '关闭浮层菜单',   onTap: () => this.viewModel.onDismiss() },
  ];

  private selectTheme(index: number): void {
    this.viewModel.onSelectTheme(index);
    this.viewModel.onDismiss();
  }

  onRender(): void {
    const { open, top, right, onDismiss } = this.viewModel;
    const { isLight, primaryText, destructive } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="free">
      <LiquidGlass
        {...GlassMaterials.sheet}
        position="absolute"
        right={right}
        top={top}
        width={216}
        height={176}
        borderRadius={24}
        glassTint={isLight ? 'rgba(255,255,255,0.72)' : 'rgba(24,28,44,0.62)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={10}
      >
        {this.rows.forEach((row, ri) => {
          <GlassPressable
            width="100%"
            height={36}
            borderRadius={12}
            marginBottom={ri < 3 ? 4 : 0}
            backgroundColor={ri === 3 ? withAlpha(destructive, 0.22) : (isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)')}
            flexDirection="row"
            alignItems="center"
            paddingLeft={12}
            onTap={row.onTap}
          >
            {row.icon !== undefined ? (
              <GlassIcon name={row.icon} size={16} color={ri === 3 ? destructive : primaryText} marginRight={5} />
            ) : undefined}
            <label value={row.title} font={systemBoldFont(13)} color={ri === 3 ? destructive : primaryText} height={18} />
          </GlassPressable>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
