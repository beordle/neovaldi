import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

export function renderControlCenterTab(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  memory: ExhibitMemory,
): void {
  <view flexDirection="column" width="100%">
    <ControlCardExhibit t={t} memory={memory} refraction={s.refraction} onRefractionChange={app.onRefractionChange} />
    <CalculatorExhibit t={t} memory={memory} />
    <MergePillsExhibit t={t} memory={memory} onToggleSheet={app.onToggleSheetBouncy} />
  </view>;
}
