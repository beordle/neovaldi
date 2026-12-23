import { Component } from 'valdi_core/src/Component';
import { AlertBannerTriggersExhibit } from '../exhibits/AlertBannerTriggersExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { LoupeSliderExhibit } from '../exhibits/LoupeSliderExhibit';
import { ModalTriggersExhibit } from '../exhibits/ModalTriggersExhibit';
import { StepperGaugeExhibit } from '../exhibits/StepperGaugeExhibit';
import { WheelPickerExhibit } from '../exhibits/WheelPickerExhibit';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

export interface ModalsTabViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  memory: ExhibitMemory;
  opticsResetCount: number;
  stepperVal: number;
  pickerIdx: number;
  bannerOpen: boolean;
}

/** The third page: the loupe slider, the stepper, the wheel picker and the overlay triggers. */
export class ModalsTab extends Component<ModalsTabViewModel> {
  private onOpenAlert = (): void => {
    this.viewModel.app.present('alert');
  };

  private onOpenActionSheet = (): void => {
    this.viewModel.app.present('actionSheet');
  };

  private onOpenPreviewMenu = (): void => {
    this.viewModel.app.present('previewMenu');
  };

  private onOpenNavDetail = (): void => {
    this.viewModel.app.present('navDetail');
  };

  onRender(): void {
    const { app, t, memory, opticsResetCount, stepperVal, pickerIdx, bannerOpen } = this.viewModel;
    <view flexDirection="column" width="100%">
      <LoupeSliderExhibit t={t} memory={memory} resetCount={opticsResetCount} />
      <StepperGaugeExhibit t={t} value={stepperVal} onChange={app.onStepperChange} />
      <WheelPickerExhibit t={t} index={pickerIdx} onChange={app.onPickerChange} />
      <AlertBannerTriggersExhibit
        t={t}
        bannerOpen={bannerOpen}
        onOpenAlert={this.onOpenAlert}
        onToggleBanner={app.onToggleBanner}
      />
      <ModalTriggersExhibit
        t={t}
        onOpenActionSheet={this.onOpenActionSheet}
        onOpenPreviewMenu={this.onOpenPreviewMenu}
        onOpenNavDetail={this.onOpenNavDetail}
      />
    </view>;
  }
}
