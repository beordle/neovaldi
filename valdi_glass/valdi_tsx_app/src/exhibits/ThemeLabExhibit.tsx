import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { newThemeSeed } from '../theme/themes';
import { ThemeTokens } from '../theme/tokens';

/** What the hue spread slider's position means, in words. */
function describeSpread(hueSpread: number): string {
  const degrees = Math.round(hueSpread * 180);
  if (degrees < 12) return `单一色相 · ${degrees}°`;
  if (degrees < 70) return `相邻色相 · ${degrees}° 内，最耐看`;
  if (degrees < 130) return `对比色相 · ${degrees}° 内`;
  return `跨越色环 · ${degrees}° 内，最张扬`;
}

export interface ThemeLabViewModel {
  t: ThemeTokens;
  /** The custom theme's recipe, which the lab shows. */
  recipe: GlassThemeRecipe;
  /** Whether the gallery is showing the theme the recipe generates. */
  applied: boolean;
  /** Called with the edited recipe; the gallery then shows its theme. */
  onChangeRecipe: (recipe: GlassThemeRecipe) => void;
}

interface ThemeLabState {
  /** The values under the finger while a slider is dragged; the recipe follows on release. */
  held: Partial<GlassThemeRecipe>;
}

/**
 * The recipe written out, so a theme worth keeping can be noted down and added to the catalog:
 * the same five values always generate the same theme.
 */
function recipeCode(recipe: GlassThemeRecipe): string {
  const percent = (value: number): number => Math.round(value * 100);
  return `配方 ${recipe.seed} · 色相 ${percent(recipe.hueSpread)} · 鲜艳 ${percent(recipe.vividness)} · 深浅 ${percent(recipe.depth)} · ${recipe.isLight ? '浅色' : '深色'}`;
}

/**
 * Edits the custom theme's recipe: shuffle its seed, and tune how far apart the hues fall, how
 * vivid and how deep. The gallery root owns the recipe and generates the theme from it.
 */
export class ThemeLabExhibit extends StatefulComponent<ThemeLabViewModel, ThemeLabState> {
  state: ThemeLabState = { held: {} };

  /** Changes the recipe, which shows the theme it makes. */
  private apply(change: Partial<GlassThemeRecipe>): void {
    this.viewModel.onChangeRecipe({ ...this.viewModel.recipe, ...change });
    this.setState({ held: {} });
  }

  private hold(change: Partial<GlassThemeRecipe>): void {
    this.setState({ held: change });
  }

  private onShuffle = (): void => this.apply({ seed: newThemeSeed() });
  private onLight = (isLight: boolean): void => this.apply({ isLight });
  // The wallpaper follows when the finger lifts; while it moves only the slider does.
  private onVividness = (vividness: number): void => this.hold({ vividness });
  private onVividnessCommit = (vividness: number): void => this.apply({ vividness });
  private onDepth = (depth: number): void => this.hold({ depth });
  private onDepthCommit = (depth: number): void => this.apply({ depth });
  private onSpread = (hueSpread: number): void => this.hold({ hueSpread });
  private onSpreadCommit = (hueSpread: number): void => this.apply({ hueSpread });

  onRender(): void {
    const s: GlassThemeRecipe = { ...this.viewModel.recipe, ...this.state.held };
    const { primaryText, subText, cardTint, activeMaterial, cardBlur } = this.viewModel.t;
    const accent = this.viewModel.t.theme.accent;
    <LiquidGlass
      {...GlassMaterials.panel}
      width="100%"
      marginBottom={12}
      borderRadius={24}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={14}
    >
      <layout flexDirection="row" alignItems="center" height={38} marginBottom={10}>
        <layout flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0}>
          <label value="主题实验室" font={systemBoldFont(15)} color={primaryText} height={20} />
          <label value={describeSpread(s.hueSpread)} font={systemFont(11)} color={subText} height={16} />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label value="色相" font={systemFont(12)} color={subText} width={34} height={16} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.hueSpread} onChange={this.onSpread} onCommit={this.onSpreadCommit} accessibilityLabel="色相跨度" />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label value="鲜艳" font={systemFont(12)} color={subText} width={34} height={16} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.vividness} onChange={this.onVividness} onCommit={this.onVividnessCommit} accessibilityLabel="鲜艳度" />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label value="深浅" font={systemFont(12)} color={subText} width={34} height={16} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.depth} onChange={this.onDepth} onCommit={this.onDepthCommit} accessibilityLabel="深浅" />
        </layout>
      </layout>
      <label
        value={this.viewModel.applied ? recipeCode(s) : '尚未应用 · 调任意一项或点「随机一套」'}
        font={systemBoldFont(11)}
        color={this.viewModel.applied ? accent : subText}
        height={16}
        marginTop={4}
      />
      <layout flexDirection="row" alignItems="center" height={44} marginTop={8}>
        <label value="浅色" font={systemFont(12)} color={subText} width={34} height={16} />
        <GlassToggle value={s.isLight} onChange={this.onLight} accessibilityLabel="浅色主题" />
        <layout flexGrow={1} flexShrink={1} flexBasis={0} marginLeft={14}>
          <GlassButton label="随机一套" role="prominent" onTap={this.onShuffle} />
        </layout>
      </layout>
    </LiquidGlass>;
  }
}
