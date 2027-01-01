import { GLASS_JFA_SHAPES, GlassJfaShapeKind, GlassMaterial } from 'glass_kit/src/GlassAttributes';
import { rgbNumber } from 'glass_kit/src/GlassColor';
import { GlassEdgeFadeEdge, GlassScrolledEdges } from 'glass_kit/src/GlassEdgeFade';
import { GlassEdgeFadeScrim } from 'glass_kit/src/GlassEdgeFadeScrim';
import { GlassMaterialName, GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { JfaGlass, LiquidGlass, MeshGradient, OpticalView, VariableBlur } from 'glass_kit/src/GlassSurface';
import { GlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Height of a swatch of a plain surface, and of a glass surface shown for its optics. */
const SWATCH_HEIGHT = height.compact;
const STAGE_HEIGHT = height.control + spacing.cardPadding;

// --- OpticalView ---

export const OPTICAL_VIEW_SPECIMEN_HEIGHT = rowsHeight(SWATCH_HEIGHT);

/** The plain container: a fill, a two-colour gradient, a shadow. */
export class OpticalViewSpecimen extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={SWATCH_HEIGHT} last={true}>
      <SpecimenCase caption="纯色" height={SWATCH_HEIGHT}>
        <OpticalView height={SWATCH_HEIGHT} borderRadius={radius.inset} backgroundColor={theme.accent} />
      </SpecimenCase>
      <SpecimenCase caption="两色渐变" height={SWATCH_HEIGHT}>
        <OpticalView
          height={SWATCH_HEIGHT}
          borderRadius={radius.inset}
          backgroundColor={theme.accent}
          backgroundColorEnd={theme.positive}
          gradAngle={90}
        />
      </SpecimenCase>
      <SpecimenCase caption="boxShadow" height={SWATCH_HEIGHT} last={true}>
        <OpticalView height={SWATCH_HEIGHT} borderRadius={radius.inset} backgroundColor={theme.thumbFill} boxShadow={theme.knobShadow} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- LiquidGlass ---

const GLASS_MATERIALS: GlassMaterial[] = ['liquid', 'crystal', 'opal', 'acrylic', 'vinyl'];

/**
 * The tint each preset of `GlassMaterials` is documented to take from the theme. It names every
 * preset, so a preset added to the kit does not compile here until it is given one.
 */
const PRESET_TINT: Record<GlassMaterialName, (theme: GlassTheme) => string> = {
  card: theme => theme.surfaceTint,
  panel: theme => theme.surfaceTint,
  stage: theme => theme.surfaceTint,
  pane: theme => theme.surfaceTint,
  row: theme => theme.surfaceTint,
  tile: theme => theme.surfaceTint,
  chip: theme => theme.surfaceTint,
  droplet: theme => theme.surfaceTint,
  sheet: theme => theme.panelTint,
  modal: theme => theme.panelTint,
  menu: theme => theme.panelTint,
  chrome: theme => theme.chromeTint,
  control: theme => theme.controlTint,
  selection: theme => theme.selectionTint,
  thumb: theme => theme.thumbFill,
  lens: theme => theme.lensTint,
};

const PRESETS_PER_ROW = 4;
const PRESET_ROWS: GlassMaterialName[][] = [];
(Object.keys(PRESET_TINT) as GlassMaterialName[]).forEach((name, index) => {
  if (index % PRESETS_PER_ROW === 0) {
    PRESET_ROWS.push([]);
  }
  PRESET_ROWS[PRESET_ROWS.length - 1].push(name);
});

export const LIQUID_GLASS_SPECIMEN_HEIGHT = rowsHeight(STAGE_HEIGHT, SWATCH_HEIGHT, ...PRESET_ROWS.map(() => SWATCH_HEIGHT));

interface LiquidGlassSpecimenState {
  taps: number;
}

/**
 * The glass surface: frosted, a lens, tappable; in each material tier; and in every preset of
 * `GlassMaterials`, each with the tint the theme has for it. Every surface says its `glassMode`,
 * since one that does not is a lens when its blur is small.
 */
export class LiquidGlassSpecimen extends StatefulComponent<{}, LiquidGlassSpecimenState> {
  state: LiquidGlassSpecimenState = { taps: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={STAGE_HEIGHT}>
      <SpecimenCase caption="frosted" height={STAGE_HEIGHT}>
        <LiquidGlass
          {...GlassMaterials.card}
          glassMode="frosted"
          glassTint={theme.surfaceTint}
          height={STAGE_HEIGHT}
          borderRadius={radius.tile}
        />
      </SpecimenCase>
      <SpecimenCase caption="lens" height={STAGE_HEIGHT}>
        <LiquidGlass {...GlassMaterials.lens} glassMode="lens" glassTint={theme.lensTint} height={STAGE_HEIGHT} borderRadius={radius.tile} />
      </SpecimenCase>
      <SpecimenCase caption="给了 onTap" height={STAGE_HEIGHT} last={true}>
        <LiquidGlass
          {...GlassMaterials.control}
          glassMode="frosted"
          glassTint={theme.controlTint}
          height={STAGE_HEIGHT}
          borderRadius={radius.tile}
          justifyContent="center"
          accessibilityLabel="可点的玻璃表面"
          onTap={this.onTap}
        >
          <label {...type.title} value={`点按 ${this.state.taps}`} textAlign="center" color={theme.primaryText} />
        </LiquidGlass>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={SWATCH_HEIGHT}>
      {GLASS_MATERIALS.forEach((material, index) => {
        <SpecimenCase caption={material} height={SWATCH_HEIGHT} last={index === GLASS_MATERIALS.length - 1}>
          <LiquidGlass
            {...GlassMaterials.card}
            glassMode="frosted"
            glassTint={theme.surfaceTint}
            glassMaterial={material}
            height={SWATCH_HEIGHT}
            borderRadius={radius.inset}
          />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    PRESET_ROWS.forEach((row, rowIndex) => {
      <SpecimenRow height={SWATCH_HEIGHT} last={rowIndex === PRESET_ROWS.length - 1}>
        {row.forEach((name, index) => {
          <SpecimenCase caption={name} height={SWATCH_HEIGHT} last={index === row.length - 1}>
            <LiquidGlass
              // Stated before the preset, which says its own mode when it has one.
              glassMode="frosted"
              {...GlassMaterials[name]}
              glassTint={PRESET_TINT[name](theme)}
              height={SWATCH_HEIGHT}
              borderRadius={radius.inset}
            />
          </SpecimenCase>;
        })}
      </SpecimenRow>;
    });
  }
}

// --- JfaGlass ---

/** The silhouettes the engine draws itself; 0 is a mask of the glyph atlas, which a page cannot give it. */
const JFA_SHAPES: Array<{ kind: GlassJfaShapeKind; caption: string; tappable?: boolean }> = [
  { kind: GLASS_JFA_SHAPES.star, caption: 'GLASS_JFA_SHAPES.star' },
  { kind: GLASS_JFA_SHAPES.heart, caption: 'GLASS_JFA_SHAPES.heart' },
  { kind: GLASS_JFA_SHAPES.heart, caption: 'onTap：按住', tappable: true },
];

function ignoreTap(): void {}

export const JFA_GLASS_SPECIMEN_HEIGHT = rowsHeight(STAGE_HEIGHT);

/** Glass in a built-in silhouette. */
export class JfaGlassSpecimen extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={STAGE_HEIGHT} last={true}>
      {JFA_SHAPES.forEach((shape, index) => {
        <SpecimenCase caption={shape.caption} height={STAGE_HEIGHT} align="flex-start" last={index === JFA_SHAPES.length - 1}>
          <JfaGlass
            width={STAGE_HEIGHT}
            height={STAGE_HEIGHT}
            jfaShapeKind={shape.kind}
            glassMode="frosted"
            glassBlurRadius={GlassMaterials.card.glassBlurRadius}
            glassTint={theme.surfaceTint}
            bevelWidth={14}
            refractStrength={14}
            accessibilityLabel={shape.tappable ? '目录样品：可点的轮廓' : undefined}
            onTap={shape.tappable ? ignoreTap : undefined}
          />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
  }
}

// --- VariableBlur ---

const BLUR_BAND_HEIGHT = height.control;
const BLUR_LEVELS = [1, 2.2, 3.5];

export const VARIABLE_BLUR_SPECIMEN_HEIGHT = rowsHeight(BLUR_BAND_HEIGHT);

/** The band whose blur deepens along it, at three depths. It blurs what is behind it: here, the wallpaper. */
export class VariableBlurSpecimen extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={BLUR_BAND_HEIGHT} last={true}>
      {BLUR_LEVELS.forEach((level, index) => {
        <SpecimenCase caption={`MaxLod=${level}`} height={BLUR_BAND_HEIGHT} last={index === BLUR_LEVELS.length - 1}>
          <VariableBlur height={BLUR_BAND_HEIGHT} borderRadius={radius.inset} varBlurMaxLod={level} justifyContent="center">
            <label {...type.labelStrong} value="Aa 文字" textAlign="center" color={theme.primaryText} />
          </VariableBlur>
        </SpecimenCase>;
      })}
    </SpecimenRow>;
  }
}

// --- GlassEdgeFadeScrim ---

const FADE_STAGE_HEIGHT = height.control * 3;
const FADE_BAND_HEIGHT = height.control;
const FADE_EDGES: GlassEdgeFadeEdge[] = ['top', 'bottom'];
const FADE_LINES = Array.from({ length: 12 }, (_, index) => `第 ${index + 1} 行 · 可滚动`);

export const GLASS_EDGE_FADE_SCRIM_SPECIMEN_HEIGHT = rowsHeight(FADE_STAGE_HEIGHT);

interface GlassEdgeFadeScrimSpecimenState {
  /** By the place of the edge in `FADE_EDGES`: something is scrolled past it. */
  under: readonly boolean[];
}

/** The band over the top of a list, and the one an app may have over the bottom, there while something is scrolled under it. */
export class GlassEdgeFadeScrimSpecimen extends StatefulComponent<{}, GlassEdgeFadeScrimSpecimenState> {
  state: GlassEdgeFadeScrimSpecimenState = { under: [false, false] };

  private readonly lists = FADE_EDGES.map((edge, index) => {
    const edges: GlassScrolledEdges = new GlassScrolledEdges(() =>
      this.setState({ under: this.state.under.map((was, place) => (place === index ? edges[edge] : was)) }),
    );
    return {
      onLayout: (frame: ElementFrame): void => edges.sized({ viewport: frame.height }),
      onContentSizeChange: (size: { height: number }): void => edges.sized({ content: size.height }),
      onScroll: (event: { y: number }): void => edges.moved(event.y),
      onScrollEnd: (event: { y: number }): void => edges.moved(event.y),
    };
  });
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={FADE_STAGE_HEIGHT} last={true}>
      {FADE_EDGES.forEach((edge, index) => {
        <SpecimenCase caption={`edge=${edge}`} height={FADE_STAGE_HEIGHT} last={index === FADE_EDGES.length - 1}>
          <view width="100%" height={FADE_STAGE_HEIGHT} borderRadius={radius.inset} slowClipping={true}>
            <scroll width="100%" height={FADE_STAGE_HEIGHT} {...this.lists[index]}>
              {FADE_LINES.forEach(line => {
                <label key={line} {...type.labelStrong} value={line} textAlign="center" color={theme.primaryText} />;
              })}
            </scroll>
            {this.state.under[index] ? <GlassEdgeFadeScrim key="band" edge={edge} height={FADE_BAND_HEIGHT} /> : undefined}
          </view>
        </SpecimenCase>;
      })}
    </SpecimenRow>;
  }
}

// --- MeshGradient ---

export const MESH_GRADIENT_SPECIMEN_HEIGHT = rowsHeight(STAGE_HEIGHT);

/** The mesh gradient: the theme's wallpaper, the same later in its animation, and nine colours of the theme's roles. */
export class MeshGradientSpecimen extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    const roles = [theme.accent, theme.positive, theme.accent, theme.warning, theme.accent, theme.positive, theme.destructive, theme.warning, theme.accent];
    <SpecimenRow height={STAGE_HEIGHT} last={true}>
      <SpecimenCase caption="主题壁纸" height={STAGE_HEIGHT}>
        <MeshGradient height={STAGE_HEIGHT} borderRadius={radius.inset} clipToBounds={true} meshColors={theme.wallpaper} meshTime={0} />
      </SpecimenCase>
      <SpecimenCase caption="meshTime=8" height={STAGE_HEIGHT}>
        <MeshGradient height={STAGE_HEIGHT} borderRadius={radius.inset} clipToBounds={true} meshColors={theme.wallpaper} meshTime={8} />
      </SpecimenCase>
      <SpecimenCase caption="九个角色色" height={STAGE_HEIGHT} last={true}>
        <MeshGradient height={STAGE_HEIGHT} borderRadius={radius.inset} clipToBounds={true} meshColors={roles.map(rgbNumber)} meshTime={0} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}
