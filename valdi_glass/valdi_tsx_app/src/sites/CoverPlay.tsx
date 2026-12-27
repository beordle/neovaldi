import { GlassCoverFlow } from 'glass_kit/src/GlassCoverFlow';
import { computeCoverFlowLayout, coverFlowPaletteFor, GlassCoverFlowItem } from 'glass_kit/src/GlassCoverFlowMath';
import { rectAt } from '../liquid/LiquidGeometry';
import { PickPlayState } from '../play/PickPlay';
import { SiteGlow } from './SiteGlow';
import { shellAround, siteAt, SITES } from './Sites';
import { PUT_BACK, SiteWallPlay } from './SiteWallPlay';

interface CoverState extends PickPlayState {
  /** The site in the middle. */
  at: number;
}

const SITE = shellAround(212);
const LAYOUT = { cardWidth: SITE.width, cardAspectRatio: SITE.height / SITE.width, gap: 18 };
/** What the cover flow keeps above its covers. */
const ABOVE = 8;
const ITEMS: readonly GlassCoverFlowItem[] = SITES.map(site => ({
  id: site.name,
  title: site.name,
  imageSrc: site.picture,
  palette: { ...coverFlowPaletteFor(site.name), shadowColor: 'rgba(0, 0, 0, 0.5)' },
}));

/** The kit's cover flow, with sites for covers: one row to leaf through. */
export class CoverPlay extends SiteWallPlay<CoverState> {
  state: CoverState = { at: 0 };

  private onTurn = (at: number): void => {
    this.flow({ at });
  };
  private onSelect = (_item: GlassCoverFlowItem, at: number): void => this.pick(at);

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { light, tint } = siteAt(this.state.at);
    const { cardWidth, cardHeight } = computeCoverFlowLayout(stage.width, LAYOUT);
    <SiteGlow key="glow" light={light} tint={tint} />;
    this.renderThings(
      heldOf => {
        this.renderFlow(cardHeight);
        SITES.forEach((site, i) => this.renderOffWall(i, site, rectAt(stage.width / 2, this.middle, cardWidth, cardHeight), heldOf(i)));
      },
      { putBackLabel: PUT_BACK },
    );
  }

  private renderFlow(cardHeight: number): void {
    const { stage } = this.viewModel;
    <layout key="flow" position="absolute" left={0} top={this.middle - cardHeight / 2 - ABOVE} width="100%">
      <GlassCoverFlow
        items={ITEMS}
        viewportWidth={stage.width}
        {...LAYOUT}
        cardRadius={24}
        dark={true}
        showAmbientMesh={false}
        showCaptionScrim={false}
        onActiveIndexChange={this.onTurn}
        onSelectItem={this.onSelect}
      />
    </layout>;
  }
}
