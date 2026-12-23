import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const FILTER_CHIPS: string[] = ['HDR', '色散', '水滴桥', '120Hz'];

interface FilterChipsState {
  chipMask: number; // one bit per chip, set while the chip is selected
}

/** Multi-select filter chips; the selected ones are tinted with the selected swatch. */
export class FilterChipsExhibit extends Exhibit<ExhibitViewModel, FilterChipsState> {
  state: FilterChipsState = { chipMask: 11 };

  private readonly swatchSource = new SwatchSource(this);

  private readonly chipHandlers = FILTER_CHIPS.map((_, index) => () => {
    this.setState({ chipMask: this.state.chipMask ^ (1 << index) });
  });

  protected memoryKey(): string {
    return 'filterChips';
  }

  onRender(): void {
    const { primaryText, surfaceTint } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const activeTint = SWATCH_COLORS[this.swatchSource.resolve()].tint;
    <view flexDirection="row" height={42} marginBottom={10}>
      {FILTER_CHIPS.forEach((chip, ci) => {
        const active = ((this.state.chipMask >> ci) & 1) === 1;
        <LiquidGlass
          {...GlassMaterials.chip}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={42}
          marginRight={ci < 3 ? 8 : 0}
          borderRadius={21}
          glassTint={active ? activeTint : surfaceTint}
          refractStrength={active ? 16 : 10}
          rimIntensity={active ? 1.25 : 0.85}
          glassMaterial={activeMaterial}
          justifyContent="center"
          alignItems="center"
          onTap={this.chipHandlers[ci]}
        >
          <layout flexDirection="row" alignItems="center">
            {active ? <GlassIcon name="check" size={14} color="#FFFFFF" marginRight={3} /> : undefined}
            <label value={chip} font={active ? systemBoldFont(12) : systemFont(12)} color={active ? '#FFFFFF' : primaryText} height={18} />
          </layout>
        </LiquidGlass>;
      })}
    </view>;
  }
}
