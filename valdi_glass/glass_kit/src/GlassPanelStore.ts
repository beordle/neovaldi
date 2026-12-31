import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassAnchor, GlassAnchorBounds } from './GlassAnchor';
import { clamp } from './GlassGeometry';
import { GlassKeyboard, KEYBOARD_GAP } from './GlassKeyboard';
import { GlassMotion } from './GlassMotion';
import { GlassStore } from './GlassStore';
import { GlassTheme } from './GlassTheme';

/** The control a panel belongs to, as far as the panel needs it. */
export interface GlassPanelSource {
  /** Size of what the panel holds, without the panel's own padding. Asked for as it is rendered. */
  panelSize(): { width: number; height: number };
  /** Renders what the panel holds, flat, on the panel's glass. */
  renderPanel(theme: GlassTheme): void;
}

/** The panel a control has open, or had open last: it is kept while it leaves the screen. */
export interface GlassPanelPresentation {
  /** Another number for each time a panel is opened. */
  serial: number;
  open: boolean;
  source: GlassPanelSource;
  /** Where the control was when the panel was opened. */
  anchor: GlassAnchor;
}

/**
 * The one panel that is open in an app, whichever field it belongs to: a `GlassColorWell`, a
 * `GlassDateField`, or a control of the app's own that is a `GlassPanelSource`. The control sits
 * deep in a page and its panel covers the screen, so the control puts it here and the
 * `GlassPanelHost` at the root shows it. The app creates one store and provides it around both
 * with `GlassPanelProvider`.
 */
export class GlassPanelStore extends GlassStore<GlassPanelPresentation | undefined> {
  private serial = 0;

  constructor() {
    super(undefined);
  }

  /** Whether the panel that is open is the one of `source`. */
  isOpenFor(source: GlassPanelSource): boolean {
    return this.current !== undefined && this.current.open && this.current.source === source;
  }

  /** Opens the panel of `source` in place of whichever is open. */
  present(source: GlassPanelSource, anchor: GlassAnchor): void {
    const presentation = { serial: ++this.serial, open: false, source, anchor };
    // In place first and then opened, so the panel arrives where it hangs instead of travelling there.
    this.set(presentation);
    this.set({ ...presentation, open: true }, GlassMotion.open);
  }

  /** What `source` shows in its panel changed: it is rendered again if it is open. */
  update(source: GlassPanelSource): void {
    if (this.isOpenFor(source)) {
      this.set({ ...this.current! });
    }
  }

  /** Closes the panel; given a source, only if the panel is that control's. */
  dismiss(source?: GlassPanelSource): void {
    const { current } = this;
    if (current === undefined || !current.open || (source !== undefined && current.source !== source)) {
      return;
    }
    this.set({ ...current, open: false }, GlassMotion.dismiss);
  }
}

/** Provides the app's one `GlassPanelStore` to its fields and to their host. */
export const GlassPanelProvider = createProviderComponentWithKeyName<GlassPanelStore>('GlassPanel');

/**
 * How far a panel that covers the root from `top` to `bottom` moves up to be clear of the
 * keyboard, which a field in it may have brought: no further than the top of `bounds`.
 */
export function panelLift(top: number, bottom: number, keyboard: GlassKeyboard | undefined, bounds: GlassAnchorBounds): number {
  return keyboard === undefined ? 0 : clamp(bottom + KEYBOARD_GAP - keyboard.top, 0, Math.max(0, top - bounds.top));
}
