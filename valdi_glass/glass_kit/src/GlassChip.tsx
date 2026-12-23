import { Component } from 'valdi_core/src/Component';
import { GlassMaterial, SurfaceViewAttributes } from './GlassAttributes';
import { glassChipLook } from './GlassChipLook';
import { GlassIcon } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_HEIGHT = GLASS_METRICS.height.menuRow;
const CHECK_SIZE = 14;
/** Either side of the label of a chip that is as wide as its label. */
const PADDING = GLASS_METRICS.space(3);

export interface GlassChipViewModel extends SurfaceViewAttributes {
  label: string;
  /** Whether the chip is chosen: it carries the accent and a check. */
  selected: boolean;
  /** Called with the other state when the chip is tapped. */
  onChange: (selected: boolean) => void;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Height in points; the chip is a capsule of it. Defaults to 40. */
  height?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** What a screen reader says. Defaults to the label. */
  accessibilityLabel?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A glass pill that is chosen or not: a filter, a tag, one of several options that do not exclude
 * each other. It stands on the wallpaper. It is as wide as its label and a padding either side
 * unless given a width or told to grow; it takes the attributes of a view for that.
 */
export class GlassChip extends Component<GlassChipViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { label, selected, onChange, enabled, height: heightOverride, glassMaterial, accessibilityLabel, theme: themeOverride, ...attributes } =
      this.viewModel;
    const theme = this.themeSource.resolve(themeOverride);
    const disabled = enabled === false;
    const look = glassChipLook(theme, selected, !disabled);
    const height = heightOverride ?? DEFAULT_HEIGHT;
    const { type } = GLASS_METRICS;
    <LiquidGlass
      {...GlassMaterials.chip}
      height={height}
      borderRadius={pillRadius(height)}
      touchAreaExtensionTop={touchExtension(height)}
      touchAreaExtensionBottom={touchExtension(height)}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel ?? label}
      paddingLeft={PADDING}
      paddingRight={PADDING}
      {...attributes}
      glassTint={look.glassTint}
      hoveredGlassTint={look.hoveredGlassTint}
      refractStrength={look.refractStrength}
      rimIntensity={look.rimIntensity}
      glassMaterial={glassMaterial}
      justifyContent="center"
      alignItems="center"
      accessibilityStateSelected={selected}
      accessibilityStateDisabled={disabled ? true : undefined}
      onTap={disabled ? undefined : this.onTap}
    >
      <layout flexDirection="row" alignItems="center">
        {look.marked ? <GlassIcon name="check" size={CHECK_SIZE} color={look.content} opacity={look.contentOpacity} marginRight={3} /> : undefined}
        <label {...(look.marked ? type.labelStrong : type.label)} value={label} color={look.content} opacity={look.contentOpacity} />
      </layout>
    </LiquidGlass>;
  }

  /** Runs inside the tap animation of the glass, so what the owner changes springs with it. */
  private onTap = (): void => {
    this.viewModel.onChange(!this.viewModel.selected);
  };
}
