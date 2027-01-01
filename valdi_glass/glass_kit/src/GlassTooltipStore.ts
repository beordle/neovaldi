import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassAnchor, GlassAnchorSide } from './GlassAnchor';
import { GlassMotion } from './GlassMotion';
import { GlassStore } from './GlassStore';

/** What a tooltip says. */
export interface GlassTooltipContent {
  text: string;
  /** The keys that do the same, drawn after the text in secondary text: `⌘K`. */
  shortcut?: string;
  /** The side of the control it shows on while there is room. Defaults to `top`. */
  side?: GlassAnchorSide;
}

/** The tooltip that is showing, or showed last: it is kept while it fades. */
export interface GlassTooltipPresentation extends GlassTooltipContent {
  /** Another number for each time a tooltip is shown. */
  serial: number;
  open: boolean;
  /** Whose tooltip it is. */
  owner: object;
  /** Where the control was when it was shown. */
  anchor: GlassAnchor;
}

/** How long a pointer rests on a control before its tooltip shows, in milliseconds. */
export const TOOLTIP_DELAY_MS = 500;
/** For this long after a tooltip was showing the next shows at once: the pointer is going along a row of controls. */
export const TOOLTIP_WARM_MS = 400;

/**
 * The one tooltip showing in an app. The control it belongs to sits deep in a page and the
 * tooltip is drawn over everything, so it is put here and the `GlassTooltipHost` at the root
 * shows it. The app creates one store and provides it around both with `GlassTooltipProvider`.
 */
export class GlassTooltipStore extends GlassStore<GlassTooltipPresentation | undefined> {
  private serial = 0;
  private closedAt = -Infinity;

  constructor(private readonly now: () => number = () => Date.now()) {
    super(undefined);
  }

  isOpenFor(owner: object): boolean {
    return this.current !== undefined && this.current.open && this.current.owner === owner;
  }

  /** How long a pointer that came over a control now waits for its tooltip, in milliseconds. */
  get delay(): number {
    return this.current?.open === true || this.now() - this.closedAt < TOOLTIP_WARM_MS ? 0 : TOOLTIP_DELAY_MS;
  }

  /** Shows `content` beside `anchor` in place of whatever shows. */
  present(owner: object, content: GlassTooltipContent, anchor: GlassAnchor): void {
    // Not animated: the host places it once it knows its size, and then fades it in.
    this.set({ ...content, serial: ++this.serial, open: true, owner, anchor });
  }

  /** What the tooltip of `owner` says changed: it is rendered again if it is showing. */
  update(owner: object, content: GlassTooltipContent): void {
    const { current } = this;
    if (
      current !== undefined &&
      this.isOpenFor(owner) &&
      (current.text !== content.text || current.shortcut !== content.shortcut || current.side !== content.side)
    ) {
      const { serial, open, anchor } = current;
      this.set({ ...content, serial, open, owner, anchor });
    }
  }

  /** Takes the tooltip away; given an owner, only if it is that owner's. */
  dismiss(owner?: object): void {
    const { current } = this;
    if (current === undefined || !current.open || (owner !== undefined && current.owner !== owner)) {
      return;
    }
    this.closedAt = this.now();
    this.set({ ...current, open: false }, GlassMotion.dismiss);
  }
}

/** Provides the app's one `GlassTooltipStore` to its controls and to their host. */
export const GlassTooltipProvider = createProviderComponentWithKeyName<GlassTooltipStore>('GlassTooltip');
