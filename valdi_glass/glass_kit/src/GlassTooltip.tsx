import { Component } from 'valdi_core/src/Component';
import { GlassAnchorSide } from './GlassAnchor';
import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassHoverScopeProvider } from './GlassHoverScope';
import { GlassTooltipTrigger } from './GlassTooltipTrigger';

export interface GlassTooltipViewModel extends SurfaceViewAttributes {
  /** What it says: what the control does, in a few words. Empty shows none. */
  text: string;
  /** The keys that do the same, drawn after the text: `⌘K`. */
  shortcut?: string;
  /** The side of the control it shows on while there is room; the opposite one otherwise. Defaults to `top`. */
  side?: GlassAnchorSide;
  /** The control. */
  children?: unknown;
}

/**
 * Gives the control inside it a tooltip, shown by the app's `GlassTooltipHost` while a mouse or a
 * pen rests on the control or a finger is held on it. It is a view as large as the control and
 * takes the same attributes as one, for its place among its neighbours.
 *
 * It is an aid to the eye and says nothing to a screen reader: a control without text of its own
 * says what it does with its `accessibilityLabel`, with or without a tooltip.
 */
export class GlassTooltip extends Component<GlassTooltipViewModel> {
  private readonly trigger = new GlassTooltipTrigger(this, () => {
    const { text, shortcut, side } = this.viewModel;
    return text === '' ? undefined : { text, shortcut, side };
  });

  onViewModelUpdate(): void {
    this.trigger.changed();
  }

  onRender(): void {
    const { text, shortcut, side, children, ...attributes } = this.viewModel;
    <GlassHoverScopeProvider value={this.trigger}>
      <view {...attributes} {...this.trigger.touch} onHoverChange={this.trigger.onHoverChange}>
        <slot />
      </view>
    </GlassHoverScopeProvider>;
  }
}
