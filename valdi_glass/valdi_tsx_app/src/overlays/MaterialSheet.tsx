import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { GalleryOpticsSource, GLASS_MATERIALS } from '../theme/GalleryOptics';
import { OverlayViewModel, SHEET_SCRIM } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

const SHEET_HEIGHT = 236;
/** How far beyond the screen edge the closed sheet travels, past its own height. */
const SHEET_PARKED_MARGIN = 32;

export interface MaterialSheetViewModel extends OverlayViewModel {
  /** Height of the strip covered by system UI at the bottom; the sheet extends through it. */
  bottomInset: number;
}

interface MaterialSheetState {
  dragY: number; // offset under the finger: positive is down, negative is rubber-banded up
}

/**
 * Bottom sheet for picking the glass material, which it reads from and sets in the page's
 * optics. It follows a downward drag one to one, resists an upward one, and closes when
 * released far enough down. Its backdrop blur and bend fade with it.
 */
export class MaterialSheet extends StatefulComponent<MaterialSheetViewModel, MaterialSheetState> {
  state: MaterialSheetState = { dragY: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);

  private readonly materialHandlers = GLASS_MATERIALS.map((_, index) => () => {
    this.animate(GlassMotion.settle, () => this.opticsSource.store?.selectMaterial(index));
  });

  private onDragOffsetChange = (offset: number): void => {
    this.setState({ dragY: offset });
  };

  onRender(): void {
    const { open, bottomInset, onDismiss } = this.viewModel;
    const { panelTint, controlFill, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial, materialIndex } = this.opticsSource.resolve();
    const { dragY } = this.state;
    const progress = open ? Math.max(0, Math.min(1, 1 - dragY / SHEET_HEIGHT)) : 0;
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="bottom"
      scrimColor={SHEET_SCRIM}
      transition="slide"
      travel={SHEET_HEIGHT + bottomInset + SHEET_PARKED_MARGIN}
      dragToDismiss={true}
      onDragOffsetChange={this.onDragOffsetChange}
    >
      <LiquidGlass
        {...GlassMaterials.sheet}
        alignSelf="stretch"
        marginLeft={12}
        marginRight={12}
        height={SHEET_HEIGHT + bottomInset}
        borderRadius={radius.panel}
        glassBlurRadius={Math.max(0.15, 1.85 * progress)}
        glassTint={panelTint}
        refractStrength={20 * progress}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        {/* Grabber */}
        <view
          width={44}
          height={5}
          borderRadius={pillRadius(5)}
          backgroundColor={controlFill}
          alignSelf="center"
          marginBottom={14}
        />
        <view flexDirection="row" alignItems="center" justifyContent="space-between" height={height.pill} marginBottom={spacing.cardGap}>
          <label {...type.headline} value="Apple Glass 材质实验室" color={primaryText} width={220} />
          <GlassPillButton label="完成" onTap={onDismiss} />
        </view>
        <label
          {...type.caption}
          value="SwiftUI Glass.regular / .clear · QuartzCore 4 介质实时切换"
          color={secondaryText}
          marginBottom={14}
        />
        <view flexDirection="row" height={height.control} marginBottom={spacing.cardGap}>
          {GLASS_MATERIALS.forEach((m, mi) => {
            <GlassPressable
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              height={height.control}
              marginRight={mi < 3 ? spacing.gap : 0}
              borderRadius={radius.row}
              backgroundColor={materialIndex === mi ? accent : controlFill}
              justifyContent="center"
              alignItems="center"
              onTap={this.materialHandlers[mi]}
            >
              <label
                {...type.bodyStrong}
                value={m.label}
                textAlign="center"
                color={materialIndex === mi ? onAccent : primaryText}
                width={72}
              />
            </GlassPressable>;
          })}
        </view>
        <label
          {...type.caption}
          value="提示：向下拖拽顶部横条可跟手关闭，向上拉带 0.55 橡皮筋阻尼"
          color={secondaryText}
          textAlign="center"
        />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
