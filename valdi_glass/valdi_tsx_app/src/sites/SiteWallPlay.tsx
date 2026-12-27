import { GlassHeld } from 'glass_kit/src/GlassPickUpOrder';
import { centreOf, Rect, rectAt } from '../liquid/LiquidGeometry';
import { PickPlay, PickPlayState } from '../play/PickPlay';
import { GlassShell } from '../wall/GlassShell';
import { FLAT } from '../wall/WallGeometry';
import { shellAround, Site } from './Sites';

/** A site up close. */
export const HELD = shellAround(306);
export const PUT_BACK = '点一下放回墙上';

/** A wall of sites, any of which can be taken off it for a closer look. */
export abstract class SiteWallPlay<State extends PickPlayState> extends PickPlay<State> {
  /** The middle of what the header leaves of the stage. */
  protected get middle(): number {
    const { stage } = this.viewModel;
    return stage.top + (stage.height - stage.top) / 2;
  }

  /** A site that cannot leave its wall itself: drawn a second time while it is off it, from `from`. */
  protected renderOffWall(id: number, site: Site, from: Rect, held: GlassHeld): void {
    if (!held.raised) {
      return;
    }
    const at = held.up ? { x: this.viewModel.stage.width / 2, y: this.middle } : centreOf(from);
    <GlassShell
      key={`off-wall-${id}`}
      rect={rectAt(at.x, at.y, HELD.width, HELD.height)}
      scale={held.up ? 1 : from.width / HELD.width}
      pose={held.turn ?? FLAT}
      lift={held.up ? 1 : 0}
      glow={site.light}
      borderRadius={34}
      zIndex={held.zIndex}
      content={(width, height) => {
        <image src={site.picture} width={width} height={height} objectFit="cover" />;
      }}
    />;
  }
}
