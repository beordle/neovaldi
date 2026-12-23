import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

const { type } = GLASS_METRICS;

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
    const { panelTint, primaryText } = this.themeSource.resolve();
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
        borderRadius={pillRadius(TOAST_HEIGHT)}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        paddingLeft={16}
        paddingRight={10}
      >
        <label {...type.bodyStrong} value={message || '操作已完成'} color={primaryText} width={180} />
        {canUndo ? <GlassPillButton label="撤销" prominent={true} onTap={onUndo} /> : undefined}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
