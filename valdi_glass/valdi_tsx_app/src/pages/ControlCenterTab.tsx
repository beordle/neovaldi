import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { ThemeLabExhibit } from '../exhibits/ThemeLabExhibit';
import { CUSTOM_THEME_INDEX } from '../theme/themes';
import { TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

export function renderControlCenterTab(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  memory: ExhibitMemory,
): void {
  <view flexDirection="column" width="100%">
    <ThemeLabExhibit
      t={t}
      memory={memory}
      applied={s.themeIndex === CUSTOM_THEME_INDEX}
      onApplyTheme={app.onApplyCustomTheme}
    />
    <ControlCardExhibit t={t} memory={memory} refraction={s.refraction} onRefractionChange={app.onRefractionChange} />
    <CalculatorExhibit t={t} memory={memory} />
    <MergePillsExhibit t={t} memory={memory} onToggleSheet={app.onToggleSheetBouncy} />
  </view>;
}
