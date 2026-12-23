import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { spacing, type } = GLASS_METRICS;

const FILTER_CHIPS: string[] = ['HDR', '色散', '水滴桥', '120Hz'];

interface FilterChipsState {
  chipMask: number; // one bit per chip, set while the chip is selected
}

/**
 * Multi-select filter chips. They are glass standing on the wallpaper, so a selected one carries
 * the accent as glass does, in `accentTint` with `onAccent` content, rather than as a flat fill.
 */
export class FilterChipsExhibit extends Exhibit<ExhibitViewModel, FilterChipsState> {
  state: FilterChipsState = { chipMask: 11 };

  private readonly chipHandlers = FILTER_CHIPS.map((_, index) => () => {
    this.setState({ chipMask: this.state.chipMask ^ (1 << index) });
  });

  protected memoryKey(): string {
    return 'filterChips';
  }

  onRender(): void {
    const { primaryText, surfaceTint, accentTint, onAccentTint: onAccent } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    <view flexDirection="row" height={42} marginBottom={spacing.cardGap}>
      {FILTER_CHIPS.forEach((chip, ci) => {
        const active = ((this.state.chipMask >> ci) & 1) === 1;
        <LiquidGlass
          {...GlassMaterials.chip}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={42}
          marginRight={ci < 3 ? spacing.gap : 0}
          borderRadius={pillRadius(42)}
          glassTint={active ? accentTint : surfaceTint}
          refractStrength={active ? 16 : 10}
          rimIntensity={active ? 1.25 : 0.85}
          glassMaterial={activeMaterial}
          justifyContent="center"
          alignItems="center"
          onTap={this.chipHandlers[ci]}
        >
          <layout flexDirection="row" alignItems="center">
            {active ? <GlassIcon name="check" size={14} color={onAccent} marginRight={3} /> : undefined}
            <label {...(active ? type.labelStrong : type.label)} value={chip} color={active ? onAccent : primaryText} />
          </layout>
        </LiquidGlass>;
      })}
    </view>;
  }
}
