import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { GlassMotion } from './GlassMotion';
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

interface GlassIconButtonState {
  pressed: boolean;
}

/** A round floating glass button holding one glyph. While pressed the glass thickens and brightens. */
export class GlassIconButton extends StatefulComponent<GlassIconButtonViewModel, GlassIconButtonState> {
  state: GlassIconButtonState = { pressed: false };

  onRender(): void {
    const { glyph, theme, accessibilityLabel, mergeGroup, materialFlags } = this.viewModel;
    const size = this.viewModel.size ?? DEFAULT_SIZE;
    const { pressed } = this.state;
    <LiquidGlass
      width={size}
      height={size}
      borderRadius={size / 2}
      glassBlurRadius={1.45}
      glassTint={theme.chromeTint}
      bevelWidth={9}
      refractStrength={pressed ? 20 : 10}
      rimIntensity={0.85}
      edrSpecularGain={pressed ? 2.2 : 1.4}
      mergeGroup={mergeGroup}
      materialFlags={materialFlags}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      onTouchStart={this.onTouchStart}
      onTouchEnd={this.onTouchEnd}
      onTap={this.onTap}
    >
      <label value={glyph} font={systemBoldFont(size * 0.38)} textAlign="center" color={theme.primaryText} height={size * 0.5} />
    </LiquidGlass>;
  }

  private setPressed(pressed: boolean): void {
    if (this.state.pressed !== pressed) {
      this.animate(pressed ? GlassMotion.press : GlassMotion.release, () => {
        this.setState({ pressed });
      });
    }
  }

  private onTouchStart = (): void => {
    this.setPressed(true);
  };

  private onTouchEnd = (): void => {
    this.setPressed(false);
  };

  private onTap = (): void => {
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false });
      this.viewModel.onTap();
    });
  };
}
