import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { Component } from 'valdi_core/src/Component';
import { CarouselExhibit } from '../exhibits/CarouselExhibit';
import { DashboardExhibit } from '../exhibits/DashboardExhibit';
import { DissolveExhibit } from '../exhibits/DissolveExhibit';
import { HoloCardExhibit } from '../exhibits/HoloCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { FluidGradientExhibit } from '../exhibits/FluidGradientExhibit';
import { PullToRefreshExhibit } from '../exhibits/PullToRefreshExhibit';
import { RangeSliderExhibit } from '../exhibits/RangeSliderExhibit';
import { ReactionBarExhibit } from '../exhibits/ReactionBarExhibit';
import { TextFieldExhibit } from '../exhibits/TextFieldExhibit';
import { VerticalCapsuleExhibit } from '../exhibits/VerticalCapsuleExhibit';

export interface InteractiveTabViewModel {
  memory: ExhibitMemory;
  showUndoToast: (message: string, undo?: () => void) => void;
}

/** The fifth page: the capsules, pull to refresh, a dashboard, reactions, the carousel, the text field and an effect. */
export class InteractiveTab extends Component<InteractiveTabViewModel> {
  onRender(): void {
    const { memory, showUndoToast } = this.viewModel;
    <view flexDirection="column" width="100%">
      <view flexDirection="row" height={178} marginBottom={GLASS_METRICS.spacing.cardGap}>
        <view flexDirection="row" width={144} height={178} marginRight={GLASS_METRICS.spacing.cardGap} alignItems="center" justifyContent="space-between">
          <VerticalCapsuleExhibit
            memory={memory}
            name="brightnessCapsule"
            label="亮度"
            initialValue={0.74}
            icon="sun"
          />
          <VerticalCapsuleExhibit
            memory={memory}
            name="volumeCapsule"
            label="音量"
            initialValue={0.56}
            icon="music"
          />
        </view>
        <PullToRefreshExhibit memory={memory} />
      </view>
      <DashboardExhibit memory={memory} />
      <ReactionBarExhibit memory={memory} />
      <CarouselExhibit memory={memory} />
      <TextFieldExhibit memory={memory} showUndoToast={showUndoToast} />
      <RangeSliderExhibit memory={memory} />
      <FluidGradientExhibit memory={memory} />
      <DissolveExhibit memory={memory} />
      <HoloCardExhibit memory={memory} />
    </view>;
  }
}
