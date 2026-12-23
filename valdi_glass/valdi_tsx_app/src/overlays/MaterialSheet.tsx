import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { GalleryOpticsSource, GLASS_MATERIALS } from '../theme/GalleryOptics';
import { OverlayViewModel } from './PresentedOverlay';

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
    const { isLight, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial, materialIndex } = this.opticsSource.resolve();
    const { dragY } = this.state;
    const progress = open ? Math.max(0, Math.min(1, 1 - dragY / SHEET_HEIGHT)) : 0;
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="bottom"
      scrimColor="rgba(0,0,0,0.24)"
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
        borderRadius={30}
        glassBlurRadius={Math.max(0.15, 1.85 * progress)}
        glassTint={isLight ? 'rgba(255,255,255,0.58)' : 'rgba(22,26,42,0.44)'}
        refractStrength={20 * progress}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={18}
      >
        {/* Grabber */}
        <view
          width={44}
          height={5}
          borderRadius={2.5}
          backgroundColor={isLight ? 'rgba(0,0,0,0.28)' : 'rgba(255,255,255,0.45)'}
          alignSelf="center"
          marginBottom={14}
        />
        <view flexDirection="row" alignItems="center" justifyContent="space-between" height={28} marginBottom={12}>
          <label value="Apple Glass 材质实验室" font={systemBoldFont(17)} color={primaryText} width={220} height={22} />
          <GlassPressable
            width={56}
            height={28}
            borderRadius={14}
            backgroundColor={isLight ? 'rgba(0,0,0,0.09)' : 'rgba(255,255,255,0.18)'}
            justifyContent="center"
            alignItems="center"
            onTap={onDismiss}
          >
            <label value="完成" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={44} height={16} />
          </GlassPressable>
        </view>
        <label
          value="SwiftUI Glass.regular / .clear · QuartzCore 4 介质实时切换"
          font={systemFont(11)}
          color={secondaryText}
          height={16}
          marginBottom={14}
        />
        <view flexDirection="row" height={46} marginBottom={12}>
          {GLASS_MATERIALS.forEach((m, mi) => {
            <GlassPressable
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              height={46}
              marginRight={mi < 3 ? 8 : 0}
              borderRadius={16}
              backgroundColor={materialIndex === mi ? accent : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')}
              justifyContent="center"
              alignItems="center"
              onTap={this.materialHandlers[mi]}
            >
              <label
                value={m.label}
                font={systemBoldFont(13)}
                textAlign="center"
                color={materialIndex === mi ? onAccent : primaryText}
                width={72}
                height={18}
              />
            </GlassPressable>;
          })}
        </view>
        <label
          value="提示：向下拖拽顶部横条可跟手关闭，向上拉带 0.55 橡皮筋阻尼"
          font={systemFont(11)}
          color={secondaryText}
          textAlign="center"
          height={16}
        />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
