import { LiquidGlassViewModel } from 'glass_kit/src/GlassAttributes';
import { GlassMaterialName, GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

export interface ExhibitCardViewModel extends LiquidGlassViewModel {
  /** The role of the card, which picks the preset its optics start from. */
  material: GlassMaterialName;
  /**
   * Whether the card bends by the page's refraction setting rather than by its preset's own.
   * Defaults to true.
   */
  followsRefraction?: boolean;
}

/**
 * The glass card an exhibit sits on: a `GlassMaterials` preset drawn in the material and with the
 * blur and refraction the visitor chose, tinted by the theme. It takes the attributes of a
 * `LiquidGlass`; a `glassTint` or `refractStrength` given to it replaces the page's.
 */
export class ExhibitCard extends Component<ExhibitCardViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly opticsSource = new GalleryOpticsSource(this);

  onRender(): void {
    const { material, followsRefraction, glassTint, refractStrength, children, ...attributes } = this.viewModel;
    const optics = this.opticsSource.resolve();
    const preset = GlassMaterials[material];
    <LiquidGlass
      {...preset}
      glassBlurRadius={optics.cardBlur}
      glassMaterial={optics.activeMaterial}
      {...attributes}
      glassTint={glassTint ?? this.themeSource.resolve().surfaceTint}
      refractStrength={refractStrength ?? (followsRefraction === false ? preset.refractStrength : optics.liveRefract)}
    >
      <slot />
    </LiquidGlass>;
  }
}
