import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component } from 'valdi_core/src/Component';
import { AlertBannerTriggersExhibit } from '../exhibits/AlertBannerTriggersExhibit';
import { LoupeSliderExhibit } from '../exhibits/LoupeSliderExhibit';
import { ModalTriggersExhibit } from '../exhibits/ModalTriggersExhibit';
import { StepperGaugeExhibit } from '../exhibits/StepperGaugeExhibit';
import { WheelPickerExhibit } from '../exhibits/WheelPickerExhibit';
import { OverlayId } from '../overlays/OverlayId';

export interface ModalsTabViewModel {
  bannerOpen: boolean;
  /** Presents an overlay in place of whichever one is showing. */
  onPresent: (overlay: OverlayId, motion?: SpringAnimationOptions) => void;
  onToggleBanner: () => void;
}

/** The third page: the loupe slider, the stepper, the wheel picker and the overlay triggers. */
export class ModalsTab extends Component<ModalsTabViewModel> {
  private onOpenAlert = (): void => {
    this.viewModel.onPresent('alert');
  };

  private onOpenActionSheet = (): void => {
    this.viewModel.onPresent('actionSheet');
  };

  private onOpenPreviewMenu = (): void => {
    this.viewModel.onPresent('previewMenu');
  };

  private onOpenNavDetail = (): void => {
    this.viewModel.onPresent('navDetail');
  };

  onRender(): void {
    const { bannerOpen, onToggleBanner } = this.viewModel;
    <view flexDirection="column" width="100%">
      <LoupeSliderExhibit />
      <StepperGaugeExhibit />
      <WheelPickerExhibit />
      <AlertBannerTriggersExhibit bannerOpen={bannerOpen} onOpenAlert={this.onOpenAlert} onToggleBanner={onToggleBanner} />
      <ModalTriggersExhibit
        onOpenActionSheet={this.onOpenActionSheet}
        onOpenPreviewMenu={this.onOpenPreviewMenu}
        onOpenNavDetail={this.onOpenNavDetail}
      />
    </view>;
  }
}
