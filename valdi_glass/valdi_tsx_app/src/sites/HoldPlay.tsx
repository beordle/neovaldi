import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidPlay } from '../play/LiquidPlay';
import { AcrylicSlab } from '../wall/AcrylicSlab';
import { WallBackdrop } from '../wall/WallBackdrop';
import { Pose } from '../wall/WallGeometry';
import { SitePreview } from './SitePreview';
import { siteAt } from './Sites';

interface HoldState extends Pose {
  site: number;
  /** The angle a drag set out from. */
  from: Pose;
}

/** Held at rest a little to the side, so that its edge shows. */
const REST: Pose = { tiltX: 10, tiltY: -26 };
const MOST = 52;

/** One site as a piece of acrylic in the hand: a finger turns it, a tap takes the next. */
export class HoldPlay extends LiquidPlay<HoldState> {
  state: HoldState = { ...REST, from: REST, site: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onBegin: () => this.put({ from: { tiltX: this.state.tiltX, tiltY: this.state.tiltY } }),
    onMove: ({ deltaX, deltaY }) => {
      const { from } = this.state;
      this.put({ tiltX: clamp(from.tiltX - deltaY * 0.3, -MOST, MOST), tiltY: clamp(from.tiltY + deltaX * 0.3, -MOST, MOST) });
    },
    onEnd: () => this.flow({ ...REST }, GlassMotion.bouncy),
  });
  private next = (): void => this.setState({ site: this.state.site + 1 });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { tiltX, tiltY } = this.state;
    const site = siteAt(this.state.site);
    const width = Math.min(250, stage.width * 0.62);
    const height = Math.min(width * 1.45, stage.height - stage.top - 130);
    <view position="absolute" left={0} top={stage.top} width="100%" height={stage.height - stage.top} {...this.drag.handlers}>
      <WallBackdrop key="backdrop" width={stage.width} height={stage.height} />
      <AcrylicSlab
        rect={{ left: (stage.width - width) / 2, top: (stage.height - stage.top - height) / 2 - 16, width, height }}
        pose={{ tiltX, tiltY }}
        thickness={24}
        borderRadius={22}
        glow={site.from}
        accessibilityLabel={`${site.name}，点一下换下一个`}
        onTap={this.next}
        print={(w, h) => {
          <SitePreview site={site} width={w} height={h} />;
        }}
      />
    </view>;
  }

  protected renderGlass(): void {}
}
