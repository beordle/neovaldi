import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DROPS } from '../liquid/LiquidDrops';
import { MARGIN, Rect } from '../liquid/LiquidGeometry';
import { PickPlayState } from '../play/PickPlay';
import { SiteGlow } from './SiteGlow';
import { siteAt } from './Sites';
import { PUT_BACK, SiteWallPlay } from './SiteWallPlay';

interface FlowState extends PickPlayState {
  /** The site the shell is around. */
  at: number;
  /** The one the last of its glass is still at. */
  tail: number;
}

const COLUMNS = 3;
const ROWS = 3;
const CELLS = Array.from({ length: COLUMNS * ROWS }, (_, i) => i);
const GAP = 24;
const GROWN = 1.08;
/** How far the shell stands out around its site. */
const RIM = 10;
/** The last of the glass sets off this much later. */
const TAIL_MS = 90;
const RADIUS = 14;
/** A finger that has gone no further than this has tapped. */
const TAP = 10;

/** One shell for the whole wall: it flows to the site under the finger, and draws the last of its glass after it. */
export class FlowPlay extends SiteWallPlay<FlowState> {
  state: FlowState = { at: 4, tail: 4 };

  private readonly following = new GlassTask(this);
  private wasAt = 4;
  private readonly drag = new DragGesture(this, {
    onBegin: ({ x, y }) => {
      this.wasAt = this.state.at;
      this.goTo(this.siteUnder(x, y));
    },
    onMove: ({ x, y }) => this.goTo(this.siteUnder(x, y)),
    onEnd: ({ x, y, deltaX, deltaY }) => {
      const under = this.siteUnder(x, y);
      if (Math.hypot(deltaX, deltaY) < TAP && under === this.wasAt) {
        this.pick(under);
      }
    },
  });

  private goTo(at: number): void {
    if (at !== this.state.at) {
      this.flow({ at }, GlassMotion.bouncy);
      this.following.after(TAIL_MS * this.viewModel.slowness, () => this.flow({ tail: at }, GlassMotion.settle));
    }
  }

  private get size(): { width: number; height: number } {
    const { stage } = this.viewModel;
    const width = (stage.width - MARGIN * 2 - GAP * (COLUMNS - 1)) / COLUMNS;
    return { width, height: Math.min(width * 1.5, (stage.height - stage.top - 60) / ROWS - GAP) };
  }
  private place(i: number): Rect {
    const { stage } = this.viewModel;
    const { width, height } = this.size;
    const top = stage.top + (stage.height - stage.top - ROWS * (height + GAP) + GAP) / 2 - 8;
    return { left: MARGIN + (i % COLUMNS) * (width + GAP), top: top + Math.floor(i / COLUMNS) * (height + GAP), width, height };
  }
  private siteUnder(x: number, y: number): number {
    const { left, top } = this.place(0);
    const { width, height } = this.size;
    const column = clamp(Math.floor((x - left + GAP / 2) / (width + GAP)), 0, COLUMNS - 1);
    return clamp(Math.floor((y - top + GAP / 2) / (height + GAP)), 0, ROWS - 1) * COLUMNS + column;
  }

  protected renderPage(): void {
    const { at, tail } = this.state;
    const { light, tint } = siteAt(at);
    <SiteGlow key="glow" light={light} tint={tint} />;
    this.renderThings(
      heldOf => {
        CELLS.forEach(i => this.renderSite(i, heldOf(i).raised));
        CELLS.forEach(i => this.renderOffWall(i, siteAt(i), around(this.place(i)), heldOf(i)));
        if (!heldOf(at).raised) {
          // It is around the one that is off the wall otherwise.
          this.renderPiece('shell', around(this.place(at)), RADIUS + RIM);
          // Well inside the shell once there, so that it adds nothing to its outline.
          this.renderPiece('tail', inset(around(this.place(tail)), 22), RADIUS);
        }
      },
      { handlers: this.drag.handlers, putBackLabel: PUT_BACK },
    );
  }

  private renderSite(i: number, away: boolean): void {
    const { at } = this.state;
    const place = this.place(i);
    const site = siteAt(i);
    <view
      key={`site-${i}`}
      position="absolute"
      {...place}
      zIndex={i === at ? 1 : 0}
      scaleX={i === at ? GROWN : 1}
      scaleY={i === at ? GROWN : 1}
      borderRadius={RADIUS}
      slowClipping
      opacity={away ? 0 : 1}
      accessibilityLabel={site.name}
      accessibilityStateSelected={i === at}
    >
      <image src={site.picture} width={place.width} height={place.height} objectFit="cover" />
      <view key="dark" position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor="rgba(6, 6, 12, 0.42)" opacity={i === at ? 0 : 1} touchEnabled={false} />
    </view>;
  }

  private renderPiece(key: string, rect: Rect, borderRadius: number): void {
    <LiquidGlass
      key={key}
      mergeGroup={DROPS}
      position="absolute"
      zIndex={2}
      {...rect}
      borderRadius={borderRadius}
      glassMode="frosted"
      glassMaterial="crystal"
      glassBlurRadius={0}
      glassTint="rgba(255, 255, 255, 0.1)"
      // Only what stands out around the site bends anything, and too little to reach back into it.
      bevelWidth={RIM}
      refractStrength={9}
      rimIntensity={1.5}
      touchEnabled={false}
    />;
  }
}

const inset = (rect: Rect, by: number): Rect => ({
  left: rect.left + by,
  top: rect.top + by,
  width: rect.width - by * 2,
  height: rect.height - by * 2,
});

/** The shell of a site that has grown at `place`. */
function around(place: Rect): Rect {
  const wider = ((GROWN - 1) * place.width) / 2 + RIM;
  const taller = ((GROWN - 1) * place.height) / 2 + RIM;
  return { left: place.left - wider, top: place.top - taller, width: place.width + wider * 2, height: place.height + taller * 2 };
}
