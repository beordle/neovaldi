import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { GlassTheme, makeGlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassHarmony, GlassThemeRecipe, generateGlassThemeSeed } from 'glass_kit/src/GlassThemeGenerator';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const HARMONIES: ReadonlyArray<{ harmony: GlassHarmony; label: string; note: string }> = [
  { harmony: 'monochrome', label: '单色', note: '一个色相，只变深浅' },
  { harmony: 'analogous', label: '类比', note: '相邻 ±30°，柔和统一' },
  { harmony: 'complementary', label: '互补', note: '相对 180°，对比最强' },
  { harmony: 'splitComplementary', label: '分补', note: '150° 与 210°，对比而不冲' },
  { harmony: 'triadic', label: '三角', note: '相隔 120°，均衡活泼' },
  { harmony: 'tetradic', label: '四角', note: '相隔 90°，最丰富' },
];
const HARMONY_LABELS = HARMONIES.map(item => item.label);

export interface ThemeLabViewModel extends ExhibitViewModel {
  /** Whether the gallery is showing the theme this lab made. */
  applied: boolean;
  onApplyTheme: (theme: GlassTheme) => void;
}

interface ThemeLabState {
  seed: number;
  harmonyIndex: number;
  isLight: boolean;
  vividness: number;
  depth: number;
}

function newSeed(): number {
  return Math.floor(Math.random() * 100000);
}

/** Generates a theme from a colour harmony: pick the harmony, shuffle the seed, tune two sliders. */
export class ThemeLabExhibit extends Exhibit<ThemeLabViewModel, ThemeLabState> {
  state: ThemeLabState = { seed: newSeed(), harmonyIndex: 3, isLight: false, vividness: 0.65, depth: 0.4 };

  protected memoryKey(): string {
    return 'themeLab';
  }

  /** Changes the recipe and shows the theme it makes. */
  private apply(change: Partial<ThemeLabState>): void {
    const next = { ...this.state, ...change };
    this.setState(change);
    const recipe: GlassThemeRecipe = {
      seed: next.seed,
      harmony: HARMONIES[next.harmonyIndex].harmony,
      isLight: next.isLight,
      vividness: next.vividness,
      depth: next.depth,
    };
    this.viewModel.onApplyTheme(makeGlassTheme(generateGlassThemeSeed(recipe)));
  }

  private onShuffle = (): void => this.apply({ seed: newSeed() });
  private onHarmony = (harmonyIndex: number): void => this.apply({ harmonyIndex });
  private onLight = (isLight: boolean): void => this.apply({ isLight });
  // The wallpaper follows when the finger lifts; while it moves only the slider does.
  private onVividness = (vividness: number): void => this.setState({ vividness });
  private onVividnessCommit = (vividness: number): void => this.apply({ vividness });
  private onDepth = (depth: number): void => this.setState({ depth });
  private onDepthCommit = (depth: number): void => this.apply({ depth });

  onRender(): void {
    const s = this.state;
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
          <label value="主题实验室 · 色彩和声" font={systemBoldFont(15)} color={primaryText} height={20} />
          <label value={HARMONIES[s.harmonyIndex].note} font={systemFont(11)} color={subText} height={16} />
        </layout>
        <label
          value={this.viewModel.applied ? `种子 #${s.seed}` : '未应用'}
          font={systemBoldFont(11)}
          textAlign="right"
          color={this.viewModel.applied ? accent : subText}
          width={92}
          height={16}
        />
      </layout>
      <GlassSegmentedControl labels={HARMONY_LABELS} selectedIndex={s.harmonyIndex} onChange={this.onHarmony} height={36} />
      <layout flexDirection="row" alignItems="center" height={40} marginTop={10}>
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
