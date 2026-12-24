import { GlassAnchor } from 'glass_kit/src/GlassAnchor';
import { OverlayId } from '../overlays/OverlayId';

/**
 * What a specimen asks of the gallery around the catalogue: its overlays are the gallery's own,
 * presented the way the gallery's pages present them. A layout that mounts no overlays gives
 * the catalogue no actions, and the specimens that need them say so instead.
 */
export interface CatalogueActions {
  /** Presents one of the gallery's overlays in place of the one showing, hung from `anchor` if one is given. */
  present: (overlay: OverlayId, anchor?: GlassAnchor) => void;
  /** Drops the notification banner in, or lifts it if it is down. */
  toggleBanner: () => void;
  /** Opens the command palette over what the gallery can do. */
  openCommandPalette: () => void;
  /** Raises the toast above the dock with `message`. */
  showToast: (message: string) => void;
}
