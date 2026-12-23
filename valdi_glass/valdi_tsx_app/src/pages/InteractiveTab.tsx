import { withAlpha } from 'glass_kit/src/GlassColor';
import { Component } from 'valdi_core/src/Component';
import { CarouselExhibit } from '../exhibits/CarouselExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { PullToRefreshExhibit } from '../exhibits/PullToRefreshExhibit';
import { RangeSliderExhibit } from '../exhibits/RangeSliderExhibit';
import { ReactionBarExhibit } from '../exhibits/ReactionBarExhibit';
import { TextFieldExhibit } from '../exhibits/TextFieldExhibit';
import { VerticalCapsuleExhibit } from '../exhibits/VerticalCapsuleExhibit';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

export interface InteractiveTabViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  memory: ExhibitMemory;
}

/** The fifth page: the capsules, pull to refresh, reactions, the carousel and the text field. */
export class InteractiveTab extends Component<InteractiveTabViewModel> {
  onRender(): void {
    const { app, t, memory } = this.viewModel;
    <view flexDirection="column" width="100%">
      <view flexDirection="row" height={178} marginBottom={14}>
        <view flexDirection="row" width={144} height={178} marginRight={12} alignItems="center" justifyContent="space-between">
          <VerticalCapsuleExhibit
            t={t}
            memory={memory}
            name="brightnessCapsule"
            initialValue={0.74}
            icon="sun"
            fillColor="rgba(255,255,255,0.88)"
            iconColorOnFill="#1C1C1E"
          />
          <VerticalCapsuleExhibit
            t={t}
            memory={memory}
            name="volumeCapsule"
            initialValue={0.56}
            icon="music"
            fillColor={withAlpha(t.theme.accent, 0.82)}
            iconColorOnFill={t.theme.onAccent}
          />
        </view>
        <PullToRefreshExhibit t={t} memory={memory} />
      </view>
      <ReactionBarExhibit t={t} memory={memory} />
      <CarouselExhibit t={t} memory={memory} />
      <TextFieldExhibit t={t} memory={memory} showUndoToast={app.showUndoToast} />
      <RangeSliderExhibit t={t} memory={memory} />
    </view>;
  }
}
