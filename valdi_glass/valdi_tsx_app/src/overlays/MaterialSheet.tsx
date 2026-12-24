import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassSheet } from 'glass_kit/src/GlassSheet';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { GalleryOpticsSource, GLASS_MATERIALS } from '../theme/GalleryOptics';
import { OverlayViewModel } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

const SHEET_HEIGHT = 236;

export interface MaterialSheetViewModel extends OverlayViewModel {
  /** Height of the strip covered by system UI at the bottom; the sheet extends through it. */
  bottomInset: number;
}

/**
 * What the kit's sheet holds here: the choice of the glass material, which it reads from and
 * sets in the page's optics.
 */
export class MaterialSheet extends Component<MaterialSheetViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);

  private readonly materialHandlers = GLASS_MATERIALS.map((_, index) => () => {
    this.animate(GlassMotion.settle, () => this.opticsSource.store?.selectMaterial(index));
  });

  onRender(): void {
    const { open, bottomInset, onDismiss } = this.viewModel;
    const { controlFill, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial, materialIndex } = this.opticsSource.resolve();
    <GlassSheet open={open} onDismiss={onDismiss} height={SHEET_HEIGHT} bottomInset={bottomInset} glassMaterial={activeMaterial}>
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
            accessibilityCategory="radio"
            accessibilityLabel={m.label}
            accessibilityStateSelected={materialIndex === mi}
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
    </GlassSheet>;
  }
}
