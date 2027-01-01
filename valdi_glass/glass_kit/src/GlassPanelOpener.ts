import { Component } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { anchorOfTap } from './GlassAnchor';
import { GlassPanelPresentation, GlassPanelProvider, GlassPanelSource, GlassPanelStore } from './GlassPanelStore';
import { GlassStoreReader, watchPartAway } from './GlassStore';

/**
 * A control's side of the panel it opens: the control keeps one as a field, gives its button the
 * two handlers, and says when what the panel shows has changed. The panel closes with the
 * control, and when the part of the app the control is in goes away.
 */
export class GlassPanelOpener {
  private readonly panels: GlassStoreReader<GlassPanelPresentation | undefined, GlassPanelStore>;
  private size = { width: 0, height: 0 };
  /** The store the panel was given to, once it has been opened. A control nobody opens follows nothing. */
  private store?: GlassPanelStore;

  constructor(private readonly owner: Component<any, any>, private readonly source: GlassPanelSource) {
    this.panels = new GlassStoreReader(owner, GlassPanelProvider);
  }

  get open(): boolean {
    return this.store !== undefined && this.store.isOpenFor(this.source);
  }

  readonly onLayout = (frame: ElementFrame): void => {
    this.size = { width: frame.width, height: frame.height };
  };

  readonly onTap = (event: TouchEvent): void => {
    if (this.store === undefined) {
      const { store } = this.panels;
      if (store === undefined) {
        return;
      }
      this.store = store;
      watchPartAway(this.owner, this.close);
      this.owner.registerDisposable(this.close);
    }
    this.store.present(this.source, anchorOfTap(event, this.size));
  };

  /** Called from the control's `onViewModelUpdate`. */
  changed(enabled: boolean): void {
    if (enabled) {
      this.store?.update(this.source);
    } else {
      this.close();
    }
  }

  readonly close = (): void => {
    this.store?.dismiss(this.source);
  };
}
