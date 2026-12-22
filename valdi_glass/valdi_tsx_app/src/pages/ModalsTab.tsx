import { AlertBannerTriggersExhibit } from '../exhibits/AlertBannerTriggersExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { LoupeSliderExhibit } from '../exhibits/LoupeSliderExhibit';
import { ModalTriggersExhibit } from '../exhibits/ModalTriggersExhibit';
import { StepperGaugeExhibit } from '../exhibits/StepperGaugeExhibit';
import { WheelPickerExhibit } from '../exhibits/WheelPickerExhibit';
import { TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

export function renderModalsTab(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  memory: ExhibitMemory,
): void {
  <view flexDirection="column" width="100%">
    <LoupeSliderExhibit t={t} memory={memory} resetCount={s.opticsResetCount} />
    <StepperGaugeExhibit t={t} value={s.stepperVal} onChange={app.onStepperChange} />
    <WheelPickerExhibit t={t} index={s.pickerIdx} onChange={app.onPickerChange} />
    <AlertBannerTriggersExhibit
      t={t}
      bannerOpen={s.bannerOpen}
      onOpenAlert={app.onOpenAlert}
      onToggleBanner={app.onToggleBanner}
    />
    <ModalTriggersExhibit
      t={t}
      onOpenActionSheet={app.onOpenActionSheet}
      onOpenPreviewMenu={app.onOpenPreviewMenu}
      onOpenNavDetail={app.onOpenNavDetail}
    />
  </view>;
}
