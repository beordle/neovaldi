import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { ExhibitCard } from '../exhibits/ExhibitCard';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { ThemeLabExhibit } from '../exhibits/ThemeLabExhibit';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from '../theme/themes';

const { height, radius, spacing, type } = GLASS_METRICS;

/** The sidebar's rows: the catalog, then the theme the lab generates. */
const SIDEBAR_THEME_LABELS = [...GALLERY_THEMES.map(item => item.label), 'Custom'];

export interface DesktopGalleryViewModel {
  title: string;
  memory: ExhibitMemory;
  themeIndex: number;
  /** The recipe of the custom theme, which the lab edits. */
  customRecipe: GlassThemeRecipe;
  onSelectTheme: (index: number) => void;
  onChangeCustomRecipe: (recipe: GlassThemeRecipe) => void;
}

/**
 * The wide layout: a sidebar of themes beside the exhibits of the phone's first page, arranged
 * in two columns. The exhibits are the phone's own, on the same stores.
 */
export class DesktopGallery extends Component<DesktopGalleryViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private readonly themeHandlers = SIDEBAR_THEME_LABELS.map((_, index) => () => this.viewModel.onSelectTheme(index));

  onRender(): void {
    const { title, memory, themeIndex, customRecipe, onChangeCustomRecipe } = this.viewModel;
    const { wallpaper, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    <view width="100%" height="100%" flexDirection="row" padding={16}>
      <MeshGradient
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        meshColors={wallpaper}
      />

      <ExhibitCard
        material="pane"
        width={232}
        height="100%"
        flexDirection="column"
        padding={spacing.panelPadding}
        marginRight={18}
        clipToBounds={true}
      >
        <label value="Valdi TSX" font={systemBoldFont(20)} color={primaryText} height={28} marginBottom={4} />
        <label {...type.label} value="Hermes · C++ Yoga · Metal" color={secondaryText} marginBottom={18} />

        {SIDEBAR_THEME_LABELS.forEach((label, idx) => {
          const active = idx === themeIndex;
          <GlassPlatter
            height={height.menuRow}
            borderRadius={radius.row}
            fillColor={active ? accent : undefined}
            justifyContent="center"
            paddingLeft={spacing.tilePadding}
            marginBottom={spacing.rowGap}
            accessibilityLabel={label}
            accessibilityStateSelected={active}
            onTap={this.themeHandlers[idx]}
          >
            <label
              {...(active ? type.title : type.item)}
              value={label}
              color={active ? onAccent : primaryText}
            />
          </GlassPlatter>;
        })}
      </ExhibitCard>

      <view flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" padding={8}>
        <label value={title} font={systemBoldFont(26)} color={primaryText} height={34} marginBottom={4} />
        <label
          {...type.label}
          value="TahoeGlassApp.tsx -> .valdimodule -> Hermes -> C++ Yoga -> ValdiGlassViewManager -> Apple Metal"
          color={secondaryText}
          marginBottom={18}
        />

        <view flexDirection="row" alignItems="flex-start" marginBottom={12}>
          <layout flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" marginRight={18}>
            <ControlCardExhibit memory={memory} />
            <ThemeLabExhibit
              recipe={customRecipe}
              applied={themeIndex === CUSTOM_THEME_INDEX}
              onChangeRecipe={onChangeCustomRecipe}
            />
          </layout>
          <layout width={280} flexDirection="column">
            <CalculatorExhibit memory={memory} />
          </layout>
        </view>

        <MergePillsExhibit memory={memory} />
      </view>
    </view>;
  }
}
