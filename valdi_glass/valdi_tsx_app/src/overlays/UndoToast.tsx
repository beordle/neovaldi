import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

const TOAST_HEIGHT = 48;
/** How far beyond the screen edge the closed toast travels, past its own height. */
const TOAST_PARKED_MARGIN = 24;

export interface UndoToastViewModel {
  open: boolean;
  message: string;
  /** Whether what the toast reports can be undone; the undo button shows only then. */
  canUndo: boolean;
  /** Distance from the bottom of the screen, which puts the toast above the dock. */
  bottom: number;
  onUndo: () => void;
}

/**
 * Toast capsule that rises above the dock, beside whatever else is showing, with an undo button
 * when there is something to undo.
 */
export class UndoToast extends Component<UndoToastViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);

  onRender(): void {
    const { open, message, canUndo, bottom, onUndo } = this.viewModel;
    const { isLight, primaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <GlassOverlay
      open={open}
      placement="bottom"
      modal={false}
      edgeInset={bottom}
      transition="slide"
      travel={TOAST_HEIGHT + bottom + TOAST_PARKED_MARGIN}
    >
      <LiquidGlass
        {...GlassMaterials.menu}
        width="84%"
        height={TOAST_HEIGHT}
        borderRadius={TOAST_HEIGHT / 2}
        glassTint={isLight ? 'rgba(255,255,255,0.88)' : 'rgba(22,26,42,0.86)'}
        glassMaterial={activeMaterial}
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        paddingLeft={16}
        paddingRight={10}
      >
        <label value={message || '操作已完成'} font={systemBoldFont(13)} color={primaryText} width={180} height={18} />
        {canUndo ? (
          <GlassPressable
            width={62}
            height={30}
            borderRadius={15}
            backgroundColor={accent}
            justifyContent="center"
            alignItems="center"
            onTap={onUndo}
          >
            <label value="撤销" font={systemBoldFont(12)} textAlign="center" color={onAccent} width={48} height={16} />
          </GlassPressable>
        ) : undefined}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
