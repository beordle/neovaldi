import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { Component } from 'valdi_core/src/Component';

const { height, spacing } = GLASS_METRICS;

/** What the switch takes of a page, with the gap under it. */
export const CATALOGUE_SWITCH_HEIGHT = height.compact + spacing.cardGap;

/** The two things the controls tab shows: the exhibits that demonstrate the controls, and the catalogue of all of them. */
const SWITCH_LABELS = ['控件演示', '组件目录'];

export interface CatalogueSwitchViewModel {
  /** Whether the catalogue is the one showing. */
  catalogueOpen: boolean;
  onChange: (catalogueOpen: boolean) => void;
}

/**
 * The switch between the demonstration of the controls and the catalogue of the kit. It is at
 * the same place on both, under the header, so switching leaves it under the finger.
 */
export class CatalogueSwitch extends Component<CatalogueSwitchViewModel> {
  // The segmented control animates the change itself.
  private onSelect = (index: number): void => {
    this.viewModel.onChange(index === 1);
  };

  onRender(): void {
    <layout marginBottom={spacing.cardGap}>
      <GlassSegmentedControl
        labels={SWITCH_LABELS}
        selectedIndex={this.viewModel.catalogueOpen ? 1 : 0}
        onChange={this.onSelect}
        height={height.compact}
      />
    </layout>;
  }
}
