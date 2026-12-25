import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidPlay } from '../play/LiquidPlay';
import { AcrylicSlab } from '../wall/AcrylicSlab';
import { WallBackdrop } from '../wall/WallBackdrop';
import { sizeAt } from '../wall/WallGeometry';
import { SitePreview } from './SitePreview';
import { siteAt } from './Sites';

interface RingState {
  /** The column straight ahead; a part of one while it turns. */
  at: number;
  pull: number;
}

const RADIUS = 330;
const STEP = 32;
const ROWS = 3;
const SITE_WIDTH = 138;
const SITE_HEIGHT = 176;
const GAP = 14;
const COLUMN = (RADIUS * STEP * Math.PI) / 180;
/** A flick turns no further than what is there to be seen going by. */
const MOST_TURN = 2;
const SIDE = 3;

/** Standing inside a ring of sites: a drag turns it, and it comes to rest with a column ahead. */
export class RingPlay extends LiquidPlay<RingState> {
  state: RingState = { at: 0, pull: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.dismiss,
    onMove: ({ deltaX }) => this.put({ pull: -deltaX / COLUMN }),
    onEnd: ({ flickX }) => {
      const now = this.state.at + this.state.pull;
      const aim = Math.round(clamp(now - (flickX * 1.4) / COLUMN, now - MOST_TURN, now + MOST_TURN));
      this.put({ at: now, pull: 0 });
      this.flow({ at: aim }, GlassMotion.dismiss);
    },
  });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const at = this.state.at + this.state.pull;
    const ahead = Math.round(at);
    const middle = stage.top + (stage.height - stage.top) / 2 - 8;
    <view position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <WallBackdrop key="backdrop" width={stage.width} height={stage.height} />
      {Array.from({ length: SIDE * 2 + 1 }, (_, i) => ahead - SIDE + i).forEach(column => {
        const degrees = clamp((column - at) * STEP, -80, 80);
        const angle = (degrees * Math.PI) / 180;
        const scale = sizeAt(RADIUS * (Math.cos(angle) - 1));
        const x = stage.width / 2 + RADIUS * Math.sin(angle) * scale;
        for (let row = 0; row < ROWS; row++) {
          const site = siteAt(column * ROWS + row);
          const y = middle + (row - (ROWS - 1) / 2) * (SITE_HEIGHT + GAP) * scale;
          <AcrylicSlab
            key={`site-${column}-${row}`}
            rect={{ left: x - SITE_WIDTH / 2, top: y - SITE_HEIGHT / 2, width: SITE_WIDTH, height: SITE_HEIGHT }}
            scale={scale}
            pose={{ tiltX: 0, tiltY: -degrees }}
            glow={site.from}
            accessibilityLabel={site.name}
            print={(w, h) => {
              <SitePreview site={site} width={w} height={h} />;
            }}
          />;
        }
      })}
    </view>;
  }

  protected renderGlass(): void {}
}
