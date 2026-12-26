import { GlassAppearance } from 'glass_kit/src/GlassAppearance';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { LiquidGlass, MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { CatalogueActions } from '../catalogue/CatalogueActions';
import { CataloguePage } from '../catalogue/CataloguePage';
import { CalculatorExhibit } from '../exhibits/CalculatorExhibit';
import { ControlCardExhibit } from '../exhibits/ControlCardExhibit';
import { DissolveExhibit } from '../exhibits/DissolveExhibit';
import { HoloCardExhibit } from '../exhibits/HoloCardExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { ExhibitCard } from '../exhibits/ExhibitCard';
import { FluidGradientExhibit } from '../exhibits/FluidGradientExhibit';
import { MergePillsExhibit } from '../exhibits/MergePillsExhibit';
import { OpticalPrimitivesExhibit } from '../exhibits/OpticalPrimitivesExhibit';
import { ThemeLabExhibit } from '../exhibits/ThemeLabExhibit';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from '../theme/themes';

const { height, radius, spacing, type } = GLASS_METRICS;

/** The sidebar's rows: the catalog, then the theme the lab generates. */
const SIDEBAR_THEME_LABELS = [...GALLERY_THEMES.map(item => item.label), 'Custom'];
/** The two things the pane beside the sidebar shows. */
const PANE_LABELS = ['展馆', '组件目录'];
/** The catalogue's column is no wider than this, so that a row of specimens stays readable on a wide window. */
const CATALOGUE_MAX_WIDTH = 720;

export interface DesktopGalleryViewModel {
  title: string;
  memory: ExhibitMemory;
  themeIndex: number;
  /** Whether the theme shows light, dark, or as the system is set. */
  appearance: GlassAppearance;
  /** The recipe of the custom theme, which the lab edits. */
  customRecipe: GlassThemeRecipe;
  /** Whether the pane shows the catalogue of the kit in place of the exhibits. */
  catalogueOpen: boolean;
  /** What the catalogue's specimens ask of the gallery: its overlays, which the app mounts over this layout. */
  catalogueActions?: CatalogueActions;
  onSelectTheme: (index: number) => void;
  onChangeAppearance: (appearance: GlassAppearance) => void;
  onChangeCustomRecipe: (recipe: GlassThemeRecipe) => void;
  onChangeCatalogueOpen: (catalogueOpen: boolean) => void;
}

/**
 * The wide layout: a sidebar of themes beside the exhibits of the phone's first page, arranged
 * in two columns, or beside the catalogue of the kit. The exhibits and the catalogue are the
 * phone's own, on the same stores. The catalogue is built when it is chosen and destroyed when
 * the exhibits are chosen again: this layout has no pager to keep it.
 */
export class DesktopGallery extends Component<DesktopGalleryViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private readonly themeHandlers = SIDEBAR_THEME_LABELS.map((_, index) => () => this.viewModel.onSelectTheme(index));

  // The segmented control animates the change itself.
  private onSelectPane = (index: number): void => {
    this.viewModel.onChangeCatalogueOpen(index === 1);
  };

  onRender(): void {
    const { title, memory, themeIndex, appearance, customRecipe, catalogueOpen, catalogueActions } = this.viewModel;
    const { onChangeAppearance, onChangeCustomRecipe } = this.viewModel;
    const { wallpaper, primaryText, secondaryText, selectionTint, selectionText } = this.themeSource.resolve();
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
        <label {...type.label} value="TSX · C++ Yoga · Liquid Glass" color={secondaryText} marginBottom={18} />

        <layout marginBottom={spacing.cardGap}>
          <GlassSegmentedControl
            labels={PANE_LABELS}
            selectedIndex={catalogueOpen ? 1 : 0}
            onChange={this.onSelectPane}
            height={height.compact}
          />
        </layout>

        <view flexDirection="column">
          {/* The chosen theme sits under the selection pill a tab bar uses: one, which slides from row to row. */}
          <LiquidGlass
            {...GlassMaterials.selection}
            position="absolute"
            left={0}
            top={themeIndex * (height.menuRow + spacing.rowGap)}
            width="100%"
            height={height.menuRow}
            borderRadius={radius.row}
            glassTint={selectionTint}
          />
          {SIDEBAR_THEME_LABELS.forEach((label, idx) => {
            const active = idx === themeIndex;
            <GlassPlatter
              key={label}
              flat
              height={height.menuRow}
              borderRadius={radius.row}
              justifyContent="center"
              paddingLeft={spacing.tilePadding}
              marginBottom={spacing.rowGap}
              accessibilityCategory="radio"
              accessibilityLabel={label}
              accessibilityStateSelected={active}
              onTap={active ? undefined : this.themeHandlers[idx]}
            >
              <label {...(active ? type.title : type.item)} value={label} color={active ? selectionText : primaryText} />
            </GlassPlatter>;
          })}
        </view>
      </ExhibitCard>

      <view flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" padding={8}>
        <label value={title} font={systemBoldFont(26)} color={primaryText} height={34} marginBottom={4} />
        <label
          {...type.label}
          value="TahoeGlassApp.tsx -> .valdimodule -> C++ Yoga -> Layer Tree -> GlassScene"
          color={secondaryText}
          marginBottom={18}
        />

        {catalogueOpen ? (
          <layout key="catalogue" flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" width="100%" maxWidth={CATALOGUE_MAX_WIDTH}>
            <CataloguePage actions={catalogueActions} />
          </layout>
        ) : (
          // Reaching into the pane's padding, so that a card's shadow is not cut at its edge.
          <scroll key="exhibits" flexGrow={1} flexShrink={1} flexBasis={0} marginLeft={-8} marginRight={-8} paddingLeft={8} paddingRight={8}>
            <view flexDirection="row" alignItems="flex-start" marginBottom={12}>
              <layout flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" marginRight={18}>
                <ControlCardExhibit memory={memory} />
                <ThemeLabExhibit
                  appearance={appearance}
                  recipe={customRecipe}
                  applied={themeIndex === CUSTOM_THEME_INDEX}
                  onChangeAppearance={onChangeAppearance}
                  onChangeRecipe={onChangeCustomRecipe}
                />
              </layout>
              <layout width={280} flexDirection="column">
                <CalculatorExhibit memory={memory} />
              </layout>
            </view>

            <MergePillsExhibit memory={memory} />
            <FluidGradientExhibit memory={memory} />
            <DissolveExhibit memory={memory} />
            <HoloCardExhibit memory={memory} />
            <OpticalPrimitivesExhibit memory={memory} />
          </scroll>
        )}
      </view>
    </view>;
  }
}
