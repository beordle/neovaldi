import { Component } from 'valdi_core/src/Component';
import { CarouselExhibit } from '../exhibits/CarouselExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { PullToRefreshExhibit } from '../exhibits/PullToRefreshExhibit';
import { RangeSliderExhibit } from '../exhibits/RangeSliderExhibit';
import { ReactionBarExhibit } from '../exhibits/ReactionBarExhibit';
import { TextFieldExhibit } from '../exhibits/TextFieldExhibit';
import { VerticalCapsuleExhibit } from '../exhibits/VerticalCapsuleExhibit';

export interface InteractiveTabViewModel {
  memory: ExhibitMemory;
  showUndoToast: (message: string, undo?: () => void) => void;
}

/** The fifth page: the capsules, pull to refresh, reactions, the carousel and the text field. */
export class InteractiveTab extends Component<InteractiveTabViewModel> {
  onRender(): void {
    const { memory, showUndoToast } = this.viewModel;
    <view flexDirection="column" width="100%">
      <view flexDirection="row" height={178} marginBottom={14}>
        <view flexDirection="row" width={144} height={178} marginRight={12} alignItems="center" justifyContent="space-between">
          <VerticalCapsuleExhibit
            memory={memory}
            name="brightnessCapsule"
            initialValue={0.74}
            icon="sun"
          />
          <VerticalCapsuleExhibit
            memory={memory}
            name="volumeCapsule"
            initialValue={0.56}
            icon="music"
          />
        </view>
        <PullToRefreshExhibit memory={memory} />
      </view>
      <ReactionBarExhibit memory={memory} />
      <CarouselExhibit memory={memory} />
      <TextFieldExhibit memory={memory} showUndoToast={showUndoToast} />
      <RangeSliderExhibit memory={memory} />
    </view>;
  }
}
