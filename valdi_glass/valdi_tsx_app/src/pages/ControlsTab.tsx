import { Component } from 'valdi_core/src/Component';
import { ButtonStylesExhibit } from '../exhibits/ButtonStylesExhibit';
import { DockTriggersExhibit } from '../exhibits/DockTriggersExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MorphCapsuleExhibit } from '../exhibits/MorphCapsuleExhibit';
import { NowPlayingExhibit } from '../exhibits/NowPlayingExhibit';
import { ScrollEdgeExhibit } from '../exhibits/ScrollEdgeExhibit';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

export interface ControlsTabViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  memory: ExhibitMemory;
  /** The status line under the button styles. */
  actionToast: string;
  tabMinimized: boolean;
  menuOpen: boolean;
}

/** The second page: button styles, the morphing capsule, the dock triggers and the player. */
export class ControlsTab extends Component<ControlsTabViewModel> {
  private onToggleSheet = (): void => {
    this.viewModel.app.toggle('sheet');
  };

  private onToggleMenu = (): void => {
    this.viewModel.app.toggle('menu');
  };

  onRender(): void {
    const { app, t, memory, actionToast, tabMinimized, menuOpen } = this.viewModel;
    <view flexDirection="column" width="100%">
      <ScrollEdgeExhibit t={t} />
      <ButtonStylesExhibit t={t} memory={memory} actionToast={actionToast} showActionToast={app.showActionToast} />
      <MorphCapsuleExhibit t={t} memory={memory} showActionToast={app.showActionToast} onToggleSheet={this.onToggleSheet} />
      <DockTriggersExhibit
        t={t}
        tabMinimized={tabMinimized}
        menuOpen={menuOpen}
        onToggleDockMinimized={app.onToggleDockMinimized}
        onToggleMenu={this.onToggleMenu}
      />
      <NowPlayingExhibit t={t} memory={memory} showActionToast={app.showActionToast} />
    </view>;
  }
}
