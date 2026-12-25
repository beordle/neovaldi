import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { LiquidPlay } from '../play/LiquidPlay';
import { AcrylicSlab } from '../wall/AcrylicSlab';
import { WallBackdrop } from '../wall/WallBackdrop';
import { FLAT, Pose } from '../wall/WallGeometry';
import { SitePreview } from './SitePreview';
import { siteAt } from './Sites';

interface SlantState {
  /** How far the wall has gone by; neighbouring columns go opposite ways. */
  scroll: number;
  pull: number;
  open?: number;
  /** Whether the one that is open has come forward, or is still at the wall. */
  forward: boolean;
}

const WALL: Pose = { tiltX: 26, tiltY: -30 };
const COLUMNS = 4;
const ROWS = 6;
const GAP = 16;
const SITE_WIDTH = 128;
const SITE_HEIGHT = 178;
const MOST_SCROLL = 330;

/** A wall of sites seen from the side: one plane in perspective, whose columns slide past each other. */
export class SlantPlay extends LiquidPlay<SlantState> {
  state: SlantState = { scroll: 0, pull: 0, forward: false };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    settle: GlassMotion.dismiss,
    onMove: ({ deltaY }) => this.put({ pull: deltaY }),
    onEnd: ({ flickY }) => {
      this.put({ scroll: this.at, pull: 0 });
      this.flow({ scroll: clamp(this.at + flickY * 1.6, -MOST_SCROLL, MOST_SCROLL) }, GlassMotion.dismiss);
    },
  });
  private get at(): number {
    return clamp(this.state.scroll + this.state.pull, -MOST_SCROLL, MOST_SCROLL);
  }
  private readonly show = Array.from({ length: COLUMNS * ROWS }, (_, i) => (): void => {
    this.put({ open: i, forward: false });
    this.flow({ forward: true }, GlassMotion.open);
  });
  private close = (): void => this.put({ open: undefined, forward: false });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const width = COLUMNS * (SITE_WIDTH + GAP);
    const height = ROWS * (SITE_HEIGHT + GAP);
    <view position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <WallBackdrop key="backdrop" width={stage.width} height={stage.height} />
      <OpticalView
        key="wall"
        {...WALL}
        position="absolute"
        left={(stage.width - width) / 2 + 20}
        top={(stage.height - height) / 2 + 20}
        width={width}
        height={height}
        ignoreParentViewport
      >
        {this.show.forEach((show, i) => {
          const column = i % COLUMNS;
          const site = siteAt(i * 2 + column);
          <AcrylicSlab
            key={`site-${i}`}
            onWall
            pose={WALL}
            rect={{
              left: column * (SITE_WIDTH + GAP),
              top: Math.floor(i / COLUMNS) * (SITE_HEIGHT + GAP) + (column % 2 === 0 ? this.at : -this.at) + (column % 2) * 60 - 30,
              width: SITE_WIDTH,
              height: SITE_HEIGHT,
            }}
            glow={site.from}
            accessibilityLabel={site.name}
            onTap={show}
            print={(w, h) => {
              <SitePreview site={site} width={w} height={h} />;
            }}
          />;
        })}
      </OpticalView>
    </view>;
    this.renderOpen();
  }

  protected renderGlass(): void {}

  private renderOpen(): void {
    const { stage } = this.viewModel;
    const { open, forward } = this.state;
    if (open === undefined) {
      return;
    }
    const site = siteAt(open * 2 + (open % COLUMNS));
    const width = 250;
    const height = 350;
    <view key="veil" position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor="rgba(0, 0, 0, 0.45)" opacity={forward ? 1 : 0} accessibilityLabel="放回墙上" onTap={this.close} />;
    <AcrylicSlab
      key="open"
      rect={{ left: (stage.width - width) / 2, top: stage.top + (stage.height - stage.top - height) / 2, width, height }}
      pose={forward ? { ...FLAT, tiltY: -8 } : WALL}
      scale={forward ? 1 : SITE_WIDTH / width}
      thickness={20}
      borderRadius={22}
      glow={site.from}
      accessibilityLabel={`${site.name}，已拿到面前`}
      onTap={this.close}
      print={(w, h) => {
        <SitePreview site={site} width={w} height={h} />;
      }}
    />;
  }
}
