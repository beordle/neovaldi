import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidDrops, LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { centreOf, Point, Rect } from '../liquid/LiquidGeometry';
import { GlassShell } from '../wall/GlassShell';
import { drawnTo, FLAT } from '../wall/WallGeometry';
import { shellAround, Site } from './Sites';

export interface HeldSiteViewModel extends LiquidDropsViewModel {
  site: Site;
  /** Where it was on the wall, and goes back to. */
  from: Rect;
  /** Called once it is back. */
  onPutBack: () => void;
}

interface HeldSiteState {
  held: boolean;
  finger?: Point;
}

const { width: WIDTH, height: HEIGHT } = shellAround(306);
/** How far around it a finger is felt. */
const REACH = 260;
const BACK_MS = 260;
/** A finger that has gone no further than this has tapped. */
const TAP = 10;

/** A site taken off the wall: it comes up close, leans to the finger that is on it, and a tap puts it back. */
export class HeldSite extends LiquidDrops<HeldSiteState, HeldSiteViewModel> {
  state: HeldSiteState = { held: false };

  private readonly moving = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: ({ x, y }) => this.lean(x, y),
    onMove: ({ x, y }) => this.lean(x, y),
    onEnd: ({ deltaX, deltaY }) => {
      if (Math.hypot(deltaX, deltaY) < TAP) {
        this.putBack();
      } else {
        this.flow({ finger: undefined }, GlassMotion.bouncy);
      }
    },
  });

  onCreate(): void {
    // It is drawn where it was first, and comes from there.
    this.moving.after(0, () => this.flow({ held: true }, GlassMotion.open));
  }

  private lean(x: number, y: number): void {
    this.flow({ finger: { x, y } }, GlassMotion.select);
  }
  private putBack = (): void => {
    this.flow({ held: false, finger: undefined }, GlassMotion.dismiss);
    this.moving.after(BACK_MS * this.viewModel.slowness, () => this.viewModel.onPutBack());
  };

  onRender(): void {
    const { stage, site, from } = this.viewModel;
    const { held, finger } = this.state;
    const middle = { x: stage.width / 2, y: stage.top + (stage.height - stage.top) / 2 };
    const at = held ? middle : centreOf(from);
    const { tiltX, tiltY } = finger === undefined ? FLAT : drawnTo(finger, middle, REACH);
    <view position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel={`${site.name}，点一下放回墙上`} onTap={this.putBack} {...this.drag.handlers}>
      <view key="veil" position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor="rgba(4, 4, 8, 0.62)" opacity={held ? 1 : 0} touchEnabled={false} />
      <GlassShell
        key="shell"
        rect={{ left: at.x - WIDTH / 2, top: at.y - HEIGHT / 2, width: WIDTH, height: HEIGHT }}
        scale={held ? 1 : from.width / WIDTH}
        pose={{ tiltX, tiltY }}
        lift={held ? 1 : 0}
        glow={site.light}
        borderRadius={34}
        content={(width, height) => {
          <image src={site.picture} width={width} height={height} objectFit="cover" />;
        }}
      />
    </view>;
  }
}
