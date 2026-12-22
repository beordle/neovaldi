import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { GlassMaterial } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const DEFAULT_SIZE = 44;

export interface GlassIconButtonViewModel {
  /** A single glyph drawn at the center of the button. */
  glyph: string;
  onTap: () => void;
  theme: GlassTheme;
  accessibilityLabel: string;
  /** Diameter in points. Defaults to 44. */
  size?: number;
  /** Glass surfaces sharing a merge group fuse into one liquid shape when close. */
  mergeGroup?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  material?: GlassMaterial;
  /** @deprecated Use `material`. Applied only when `material` is not given. */
  materialFlags?: number;
}

/** A round floating glass button holding one glyph. While pressed the glass thickens and brightens. */
export class GlassIconButton extends Component<GlassIconButtonViewModel> {
  onRender(): void {
    const { glyph, theme, accessibilityLabel, mergeGroup, material } = this.viewModel;
    const size = this.viewModel.size ?? DEFAULT_SIZE;
    <LiquidGlass
      {...GlassMaterials.chrome}
      width={size}
      height={size}
      borderRadius={size / 2}
      glassTint={theme.chromeTint}
      mergeGroup={mergeGroup}
      glassMaterial={material}
      materialFlags={material === undefined ? this.viewModel.materialFlags : undefined}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      onTap={this.viewModel.onTap}
    >
      <label value={glyph} font={systemBoldFont(size * 0.38)} textAlign="center" color={theme.primaryText} height={size * 0.5} />
    </LiquidGlass>;
  }
}
