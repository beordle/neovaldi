import { GlassAnchor } from 'glass_kit/src/GlassAnchor';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component } from 'valdi_core/src/Component';
import { ButtonStylesExhibit } from '../exhibits/ButtonStylesExhibit';
import { DockTriggersExhibit } from '../exhibits/DockTriggersExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MorphCapsuleExhibit } from '../exhibits/MorphCapsuleExhibit';
import { NowPlayingExhibit } from '../exhibits/NowPlayingExhibit';
import { ScrollEdgeExhibit } from '../exhibits/ScrollEdgeExhibit';
import { OverlayId } from '../overlays/OverlayId';

export interface ControlsTabViewModel {
  memory: ExhibitMemory;
  /** The status line under the button styles. */
  actionToast: string;
  tabMinimized: boolean;
  menuOpen: boolean;
  /** Replaces the status line. */
  showActionToast: (message: string) => void;
  onToggleDockMinimized: () => void;
  /** Presents an overlay, or dismisses it if it is showing, on `motion` if given. */
  onToggleOverlay: (overlay: OverlayId, motion?: SpringAnimationOptions, anchor?: GlassAnchor) => void;
}

/** The second page: button styles, the morphing capsule, the dock triggers and the player. */
export class ControlsTab extends Component<ControlsTabViewModel> {
  private onToggleSheet = (): void => {
    this.viewModel.onToggleOverlay('sheet');
  };

  private onToggleMenu = (anchor: GlassAnchor): void => {
    this.viewModel.onToggleOverlay('menu', undefined, anchor);
  };

  onRender(): void {
    const { memory, actionToast, tabMinimized, menuOpen, showActionToast, onToggleDockMinimized } = this.viewModel;
    <view flexDirection="column" width="100%">
      <ScrollEdgeExhibit />
      <ButtonStylesExhibit memory={memory} actionToast={actionToast} showActionToast={showActionToast} />
      <MorphCapsuleExhibit memory={memory} showActionToast={showActionToast} onToggleSheet={this.onToggleSheet} />
      <DockTriggersExhibit
        tabMinimized={tabMinimized}
        menuOpen={menuOpen}
        onToggleDockMinimized={onToggleDockMinimized}
        onToggleMenu={this.onToggleMenu}
      />
      <NowPlayingExhibit memory={memory} showActionToast={showActionToast} />
    </view>;
  }
}
