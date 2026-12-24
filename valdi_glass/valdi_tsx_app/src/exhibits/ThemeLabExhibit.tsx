import { GlassAppearance } from 'glass_kit/src/GlassAppearance';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { findSourceColors, themeRecipeOf } from 'glass_kit/src/GlassSourceColor';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { newThemeSeed } from '../theme/themes';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

/** The appearances the lab offers, in the order of `APPEARANCE_LABELS`. */
const APPEARANCES: readonly GlassAppearance[] = ['system', 'light', 'dark'];
const APPEARANCE_LABELS = ['跟随系统', '浅色', '深色'];

/** Height of a picture colours are taken from. */
const PICTURE_HEIGHT = 52;

/** What the hue spread slider's position means, in words. */
function describeSpread(hueSpread: number): string {
  const degrees = Math.round(hueSpread * 180);
  if (degrees < 12) return `单一色相 · ${degrees}°`;
  if (degrees < 70) return `相邻色相 · ${degrees}° 内，最耐看`;
  if (degrees < 130) return `对比色相 · ${degrees}° 内`;
  return `跨越色环 · ${degrees}° 内，最张扬`;
}

export interface ThemeLabViewModel {
  /** Whether the gallery's theme, whichever it is, shows light, dark, or as the system is set. */
  appearance: GlassAppearance;
  /** The custom theme's recipe, which the lab shows. */
  recipe: GlassThemeRecipe;
  /** Whether the gallery is showing the theme the recipe generates. */
  applied: boolean;
  onChangeAppearance: (appearance: GlassAppearance) => void;
  /** Called with the edited recipe; the gallery then shows its theme. */
  onChangeRecipe: (recipe: GlassThemeRecipe) => void;
}

interface ThemeLabState {
  /** The values under the finger while a slider is dragged; the recipe follows on release. */
  held: Partial<GlassThemeRecipe>;
  /** The picture the recipe was made from, as an index into `SAMPLE_PICTURES`. */
  picture?: number;
}

/**
 * The recipe written out, so a theme worth keeping can be noted down and added to the catalog:
 * the same values always generate the same theme.
 */
function recipeCode(recipe: GlassThemeRecipe, picture: string | undefined): string {
  const percent = (value: number): number => Math.round(value * 100);
  const from = picture === undefined ? `配方 ${recipe.seed}` : `取自「${picture}」`;
  return `${from} · 色相 ${percent(recipe.hueSpread)} · 鲜艳 ${percent(recipe.vividness)} · 深浅 ${percent(recipe.depth)}`;
}

/**
 * Edits the custom theme's recipe: shuffle its seed, and tune how far apart the hues fall, how
 * vivid and how deep. A recipe makes the theme's light side and its dark one; which of them shows
 * is the appearance, chosen here for every theme. A picture gives a recipe of its colours. The
 * gallery root owns the recipe and the appearance.
 */
export class ThemeLabExhibit extends StatefulComponent<ThemeLabViewModel, ThemeLabState> {
  private readonly themeSource = new GlassThemeSource(this);
  /** The picture whose colours are being found: one, the last that was tapped. */
  private readonly reading = new GlassTask(this);

  state: ThemeLabState = { held: {} };

  /** Changes the recipe, which shows the theme it makes. */
  private apply(change: Partial<GlassThemeRecipe>): void {
    this.viewModel.onChangeRecipe({ ...this.viewModel.recipe, ...change });
    this.setState({ held: {} });
  }

  private hold(change: Partial<GlassThemeRecipe>): void {
    this.setState({ held: change });
  }

  private onShuffle = (): void => {
    this.reading.cancel();
    this.setState({ picture: undefined });
    // The hues are the seed's again, not a picture's.
    this.apply({ seed: newThemeSeed(), hue: undefined, accentHue: undefined, accentChroma: undefined });
  };
  private readonly pictureHandlers = SAMPLE_PICTURES.map(({ url }, picture) => () => {
    let colors: string[] = [];
    this.reading.wait(
      done =>
        findSourceColors(url, found => {
          colors = found;
          done();
        }),
      () => {
        if (colors.length > 0) {
          this.setState({ picture });
          this.apply(themeRecipeOf(colors[0], colors[1]));
        }
      },
    );
  });
  private onSelectAppearance = (index: number): void => this.viewModel.onChangeAppearance(APPEARANCES[index]);
  // The wallpaper follows when the finger lifts; while it moves only the slider does.
  private onVividness = (vividness: number): void => this.hold({ vividness });
  private onVividnessCommit = (vividness: number): void => this.apply({ vividness });
  private onDepth = (depth: number): void => this.hold({ depth });
  private onDepthCommit = (depth: number): void => this.apply({ depth });
  private onSpread = (hueSpread: number): void => this.hold({ hueSpread });
  private onSpreadCommit = (hueSpread: number): void => this.apply({ hueSpread });

  private renderPictures(ringColor: string): void {
    const applied = this.viewModel.applied ? this.state.picture : undefined;
    <layout flexDirection="row" height={PICTURE_HEIGHT} marginTop={8}>
      {SAMPLE_PICTURES.forEach(({ name, url }, index) => {
        <GlassPressable
          key={name}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          marginLeft={index === 0 ? 0 : 8}
          padding={3}
          borderRadius={14}
          backgroundColor={applied === index ? ringColor : 'rgba(0,0,0,0)'}
          accessibilityLabel={`取色：${name}`}
          accessibilityStateSelected={applied === index}
          onTap={this.pictureHandlers[index]}
        >
          <image src={url} width="100%" height="100%" objectFit="cover" borderRadius={11} />
        </GlassPressable>;
      })}
    </layout>;
  }

  onRender(): void {
    const s: GlassThemeRecipe = { ...this.viewModel.recipe, ...this.state.held };
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText, accentText } = theme;
    <ExhibitCard
      material="panel"
      followsRefraction={false}
      width="100%"
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <layout flexDirection="row" alignItems="center" height={38} marginBottom={10}>
        <layout flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0}>
          <label {...type.title} value="主题实验室" color={primaryText} />
          <label {...type.caption} value={describeSpread(s.hueSpread)} color={secondaryText} />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label {...type.label} value="色相" color={secondaryText} width={34} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.hueSpread} onChange={this.onSpread} onCommit={this.onSpreadCommit} accessibilityLabel="色相跨度" />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label {...type.label} value="鲜艳" color={secondaryText} width={34} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.vividness} onChange={this.onVividness} onCommit={this.onVividnessCommit} accessibilityLabel="鲜艳度" />
        </layout>
      </layout>
      <layout flexDirection="row" alignItems="center" height={40}>
        <label {...type.label} value="深浅" color={secondaryText} width={34} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSlider value={s.depth} onChange={this.onDepth} onCommit={this.onDepthCommit} accessibilityLabel="深浅" />
        </layout>
      </layout>
      <label
        {...type.captionStrong}
        value={this.viewModel.applied ? recipeCode(s, this.state.picture === undefined ? undefined : SAMPLE_PICTURES[this.state.picture].name) : '尚未应用 · 调任意一项、点一张图片取色，或随机一套'}
        color={this.viewModel.applied ? accentText : secondaryText}
        marginTop={4}
      />
      <layout flexDirection="row" alignItems="center" height={44} marginTop={8}>
        <label {...type.label} value="外观" color={secondaryText} width={34} />
        <layout flexGrow={1} flexShrink={1} flexBasis={0}>
          <GlassSegmentedControl
            labels={APPEARANCE_LABELS}
            selectedIndex={APPEARANCES.indexOf(this.viewModel.appearance)}
            onChange={this.onSelectAppearance}
            accessibilityLabel="外观"
          />
        </layout>
      </layout>
      {this.renderPictures(primaryText)}
      <layout marginTop={8}>
        <GlassButton label="随机一套" role="accent" onTap={this.onShuffle} />
      </layout>
    </ExhibitCard>;
  }
}
