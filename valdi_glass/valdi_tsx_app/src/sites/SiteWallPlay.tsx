import { Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { HeldSite } from './HeldSite';
import { Site } from './Sites';

export interface SiteWallState {
  /** The site that is off the wall, and the place it left. */
  taken?: { site: Site; from: Rect };
}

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
    if (taken !== undefined) {
      <HeldSite key="held" {...this.viewModel} site={taken.site} from={taken.from} onPutBack={this.onPutBack} />;
    }
  }
}
