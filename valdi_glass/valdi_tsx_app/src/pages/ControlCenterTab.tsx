import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Component } from 'valdi_core/src/Component';
import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { ThemeLabExhibit } from '../exhibits/ThemeLabExhibit';
import { TahoeGlassController, ThemeTokens } from '../theme/tokens';

export interface ControlCenterTabViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  memory: ExhibitMemory;
  /** Whether the theme on show is the one the lab generated. */
  customThemeApplied: boolean;
  refraction: number;
}

/** The first page: the theme lab, the control card, the calculator and the merging pills. */
export class ControlCenterTab extends Component<ControlCenterTabViewModel> {
  // The sheet comes and goes on the overshooting spring the star's pulse uses.
  private onToggleSheet = (): void => {
    this.viewModel.app.toggle('sheet', GlassMotion.bouncy);
  };

  onRender(): void {
    const { app, t, memory, customThemeApplied, refraction } = this.viewModel;
    <view flexDirection="column" width="100%">
      <ThemeLabExhibit t={t} memory={memory} applied={customThemeApplied} onApplyTheme={app.onApplyCustomTheme} />
      <ControlCardExhibit t={t} memory={memory} refraction={refraction} onRefractionChange={app.onRefractionChange} />
      <CalculatorExhibit t={t} memory={memory} />
      <MergePillsExhibit t={t} memory={memory} onToggleSheet={this.onToggleSheet} />
    </view>;
  }
}
