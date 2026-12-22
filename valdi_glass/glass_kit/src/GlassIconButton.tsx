import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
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
  materialFlags?: number;
}

/** A round floating glass button holding one glyph. */
export class GlassIconButton extends Component<GlassIconButtonViewModel> {
  onRender(): void {
    const { glyph, theme, accessibilityLabel, mergeGroup, materialFlags } = this.viewModel;
    const size = this.viewModel.size ?? DEFAULT_SIZE;
    <LiquidGlass
      width={size}
      height={size}
      borderRadius={size / 2}
      glassBlurRadius={1.45}
      glassTint={theme.chromeTint}
      bevelWidth={9}
      refractStrength={10}
      rimIntensity={0.85}
      mergeGroup={mergeGroup}
      materialFlags={materialFlags}
      springDuration={0.4}
      springBounce={0.18}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      onTap={this.onTap}
    >
      <label value={glyph} font={systemBoldFont(size * 0.38)} textAlign="center" color={theme.primaryText} height={size * 0.5} />
    </LiquidGlass>;
  }

  private onTap = (): void => {
    this.viewModel.onTap();
  };
}
