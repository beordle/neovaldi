import { GlassAppearance } from 'glass_kit/src/GlassAppearance';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component } from 'valdi_core/src/Component';
import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { ThemeLabExhibit } from '../exhibits/ThemeLabExhibit';
import { OverlayId } from '../overlays/OverlayId';

export interface ControlCenterTabViewModel {
  memory: ExhibitMemory;
  /** Whether the theme shows light, dark, or as the system is set. */
  appearance: GlassAppearance;
  /** The recipe of the custom theme, which the lab edits. */
  customRecipe: GlassThemeRecipe;
  /** Whether the theme on show is the custom one. */
  customThemeApplied: boolean;
  onChangeAppearance: (appearance: GlassAppearance) => void;
  onChangeCustomRecipe: (recipe: GlassThemeRecipe) => void;
  /** Presents an overlay, or dismisses it if it is showing, on `motion` if given. */
  onToggleOverlay: (overlay: OverlayId, motion?: SpringAnimationOptions) => void;
}

/** The first page: the theme lab, the control card, the calculator and the merging pills. */
export class ControlCenterTab extends Component<ControlCenterTabViewModel> {
  // The sheet comes and goes on the overshooting spring the star's pulse uses.
  private onToggleSheet = (): void => {
    this.viewModel.onToggleOverlay('sheet', GlassMotion.bouncy);
  };

  onRender(): void {
    const { memory, appearance, customRecipe, customThemeApplied, onChangeAppearance, onChangeCustomRecipe } = this.viewModel;
    <view flexDirection="column" width="100%">
      <ThemeLabExhibit
        appearance={appearance}
        recipe={customRecipe}
        applied={customThemeApplied}
        onChangeAppearance={onChangeAppearance}
        onChangeRecipe={onChangeCustomRecipe}
      />
      <ControlCardExhibit memory={memory} />
      <CalculatorExhibit memory={memory} />
      <MergePillsExhibit memory={memory} onToggleSheet={this.onToggleSheet} />
    </view>;
  }
}
