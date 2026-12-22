import { ButtonStylesExhibit } from '../exhibits/ButtonStylesExhibit';
import { DockTriggersExhibit } from '../exhibits/DockTriggersExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MorphCapsuleExhibit } from '../exhibits/MorphCapsuleExhibit';
import { NowPlayingExhibit } from '../exhibits/NowPlayingExhibit';
import { ScrollEdgeExhibit } from '../exhibits/ScrollEdgeExhibit';
import { TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

export function renderControlsTab(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  memory: ExhibitMemory,
): void {
  <view flexDirection="column" width="100%">
    <ScrollEdgeExhibit t={t} />
    <ButtonStylesExhibit t={t} memory={memory} actionToast={s.actionToast} showActionToast={app.showActionToast} />
    <MorphCapsuleExhibit t={t} memory={memory} showActionToast={app.showActionToast} onToggleSheet={app.onToggleSheet} />
    <DockTriggersExhibit
      t={t}
      tabMinimized={s.tabMinimized}
      menuOpen={s.menuOpen}
      onToggleDockMinimized={app.onToggleDockMinimized}
      onToggleMenu={app.onToggleMenu}
    />
    <NowPlayingExhibit t={t} memory={memory} showActionToast={app.showActionToast} />
  </view>;
}
