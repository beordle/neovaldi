import { centreOf, Rect, rectAt } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { GlassShell } from '../wall/GlassShell';
import { Held } from '../wall/Held';
import { shellAround, Site } from './Sites';

export interface SiteWallState {
  /** The site that is off the wall, and the place it left. */
  taken?: { site: Site; from: Rect };
}

const HELD = shellAround(306);

/** A wall of sites, any of which can be taken off it for a closer look. */
export abstract class SiteWallPlay<State extends SiteWallState> extends LiquidPlay<State> {
  protected take(site: Site, from: Rect): void {
    const change: SiteWallState = { taken: { site, from } };
    this.put(change as Partial<State>);
  }
  private onPutBack = (): void => {
    const change: SiteWallState = { taken: undefined };
    this.put(change as Partial<State>);
  };

  protected renderGlass(): void {
    const { taken } = this.state;
    if (taken === undefined) {
      return;
    }
    const { site, from } = taken;
    <Held
      key="held"
      {...this.viewModel}
      accessibilityLabel={`${site.name}，点一下放回墙上`}
      onPutBack={this.onPutBack}
      render={({ up, middle, tiltX, tiltY }) => {
        const at = up === 1 ? middle : centreOf(from);
        <GlassShell
          key="shell"
          rect={rectAt(at.x, at.y, HELD.width, HELD.height)}
          scale={up === 1 ? 1 : from.width / HELD.width}
          pose={{ tiltX, tiltY }}
          lift={up}
          glow={site.light}
          borderRadius={34}
          content={(width, height) => {
            <image src={site.picture} width={width} height={height} objectFit="cover" />;
          }}
        />;
      }}
    />;
  }
}
