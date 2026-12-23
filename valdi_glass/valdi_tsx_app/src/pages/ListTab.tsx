import { GlassAnchor } from 'glass_kit/src/GlassAnchor';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { ColorPickerExhibit } from '../exhibits/ColorPickerExhibit';
import { DisclosureExhibit } from '../exhibits/DisclosureExhibit';
import { Exhibit, ExhibitViewModel } from '../exhibits/Exhibit';
import { FilterChipsExhibit } from '../exhibits/FilterChipsExhibit';
import { MacListBenchExhibit } from '../exhibits/MacListBenchExhibit';
import { PickerTriggersExhibit } from '../exhibits/PickerTriggersExhibit';
import { ProgressExhibit } from '../exhibits/ProgressExhibit';
import { SwipeRowExhibit } from '../exhibits/SwipeRowExhibit';
import { GALLERY_HEADER_HEIGHT } from '../gallery/Chrome';
import { OverlayId } from '../overlays/OverlayId';

/** What the mode control takes of the page, with the gap under it. */
const MODE_CONTROL_HEIGHT = GLASS_METRICS.height.compact + GLASS_METRICS.spacing.cardGap;

const LIST_MODE_LABELS = ['表单与菜单', '访达与监视器 (120)'];

export interface ListTabViewModel extends ExhibitViewModel {
  /** Presents an overlay in place of whichever one is showing. */
  onPresent: (overlay: OverlayId, motion?: SpringAnimationOptions, anchor?: GlassAnchor) => void;
  /** Height of the page that shows above the dock when it is scrolled to its top. */
  pageHeight: number;
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface ListTabState {
  /** Whether the page shows the 120-row list benchmark rather than the form controls. */
  benchMode: boolean;
}

/**
 * The fourth page: the list benchmark, or the form controls a list is built from. Which of the
 * two is the page's own state, remembered like an exhibit's while another tab is showing.
 */
export class ListTab extends Exhibit<ListTabViewModel, ListTabState> {
  state: ListTabState = { benchMode: true };

  protected memoryKey(): string {
    return 'listTab';
  }

  // The segmented control animates the change itself.
  private onSelectMode = (index: number): void => {
    this.setState({ benchMode: index === 1 });
  };

  private onOpenDatePicker = (): void => {
    this.viewModel.onPresent('datePicker');
  };

  private onOpenPullMenu = (anchor: GlassAnchor): void => {
    this.viewModel.onPresent('pullMenu', undefined, anchor);
  };

  onRender(): void {
    const { memory, showUndoToast } = this.viewModel;
    const { benchMode } = this.state;
    <view flexDirection="column" width="100%">
      <layout marginBottom={GLASS_METRICS.spacing.cardGap}>
        <GlassSegmentedControl
          labels={LIST_MODE_LABELS}
          selectedIndex={benchMode ? 1 : 0}
          onChange={this.onSelectMode}
          height={GLASS_METRICS.height.compact}
        />
      </layout>

      {benchMode ? (
        <MacListBenchExhibit memory={memory} availableHeight={this.viewModel.pageHeight - GALLERY_HEADER_HEIGHT - MODE_CONTROL_HEIGHT} />
      ) : (
        <view flexDirection="column" width="100%">
          <SwipeRowExhibit memory={memory} showUndoToast={showUndoToast} />
          <DisclosureExhibit memory={memory} />
          <ColorPickerExhibit />
          <ProgressExhibit memory={memory} />
          <FilterChipsExhibit memory={memory} />
          <PickerTriggersExhibit onOpenDatePicker={this.onOpenDatePicker} onOpenPullMenu={this.onOpenPullMenu} />
        </view>
      )}
    </view>;
  }
}
