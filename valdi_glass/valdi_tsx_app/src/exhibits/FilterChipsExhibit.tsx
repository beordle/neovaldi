import { GlassChip } from 'glass_kit/src/GlassChip';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { spacing } = GLASS_METRICS;

/** Height of the chips on the page, 2 points more than the kit's own. */
const CHIP_HEIGHT = 42;

const FILTER_CHIPS: string[] = ['HDR', '色散', '水滴桥', '120Hz'];

interface FilterChipsState {
  chipMask: number; // one bit per chip, set while the chip is selected
}

/** Multi-select filter chips: the kit's chips in a row, each taking an equal share of it. */
export class FilterChipsExhibit extends Exhibit<ExhibitViewModel, FilterChipsState> {
  state: FilterChipsState = { chipMask: 11 };

  private readonly chipHandlers = FILTER_CHIPS.map((_, index) => () => {
    this.setState({ chipMask: this.state.chipMask ^ (1 << index) });
  });

  protected memoryKey(): string {
    return 'filterChips';
  }

  onRender(): void {
    const { activeMaterial } = this.opticsSource.resolve();
    <view flexDirection="row" height={CHIP_HEIGHT} marginBottom={spacing.cardGap}>
      {FILTER_CHIPS.forEach((chip, ci) => {
        <GlassChip
          label={chip}
          selected={((this.state.chipMask >> ci) & 1) === 1}
          onChange={this.chipHandlers[ci]}
          height={CHIP_HEIGHT}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          // The row is shared out, and a narrow screen leaves a label no room to spare.
          paddingLeft={0}
          paddingRight={0}
          marginRight={ci < FILTER_CHIPS.length - 1 ? spacing.gap : 0}
          glassMaterial={activeMaterial}
        />;
      })}
    </view>;
  }
}
