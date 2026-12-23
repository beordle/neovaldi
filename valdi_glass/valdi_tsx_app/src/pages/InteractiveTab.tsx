import { withAlpha } from 'glass_kit/src/GlassColor';
import { CarouselExhibit } from '../exhibits/CarouselExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { PullToRefreshExhibit } from '../exhibits/PullToRefreshExhibit';
import { RangeSliderExhibit } from '../exhibits/RangeSliderExhibit';
import { ReactionBarExhibit } from '../exhibits/ReactionBarExhibit';
import { TextFieldExhibit } from '../exhibits/TextFieldExhibit';
import { VerticalCapsuleExhibit } from '../exhibits/VerticalCapsuleExhibit';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

export function renderInteractiveTab(app: TahoeGlassController, t: ThemeTokens, memory: ExhibitMemory): void {
  <view flexDirection="column" width="100%">
    <view flexDirection="row" height={178} marginBottom={14}>
      <view flexDirection="row" width={144} height={178} marginRight={12} alignItems="center" justifyContent="space-between">
        <VerticalCapsuleExhibit
          t={t}
          memory={memory}
          name="brightnessCapsule"
          initialValue={0.74}
          glyph="☀"
          fillColor="rgba(255,255,255,0.88)"
          glyphColorOnFill="#1C1C1E"
        />
        <VerticalCapsuleExhibit
          t={t}
          memory={memory}
          name="volumeCapsule"
          initialValue={0.56}
          glyph="♪"
          fillColor={withAlpha(t.theme.accent, 0.82)}
          glyphColorOnFill={t.theme.onAccent}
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
