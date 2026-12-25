import { Component } from 'valdi_core/src/Component';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { anchorOfTap } from './GlassAnchor';
import { GlassMaterial } from './GlassAttributes';
import { GlassIconButton, iconButtonIconSize } from './GlassIconButton';
import { GlassIconName } from './GlassIconOutlines';
import { GlassMenuItem, GlassMenuPresentation, GlassMenuProvider, GlassMenuStore } from './GlassMenuStore';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassStoreReader, watchPartAway } from './GlassStore';
import { GlassTheme } from './GlassTheme';

export interface GlassMenuButtonViewModel {
  icon: GlassIconName;
  /** What a screen reader says: the button has no text of its own. */
  accessibilityLabel: string;
  items: readonly GlassMenuItem[];
  /** Diameter in points. Defaults to 44. */
  size?: number;
  /** False takes the control out of use. Defaults to true. */
  enabled?: boolean;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A round glass button whose glass grows into a menu when tapped, and shrinks back into the
 * button when the menu closes. The app needs a `GlassMenuProvider` around it and a
 * `GlassMenuHost` at its root, which draws the glass while it is not a button.
 */
export class GlassMenuButton extends Component<GlassMenuButtonViewModel> {
  private readonly menus = new GlassStoreReader<GlassMenuPresentation | undefined, GlassMenuStore>(this, GlassMenuProvider);

  private get size(): number {
    return this.viewModel.size ?? GLASS_METRICS.height.control;
  }

  private onTap = (event: TouchEvent): void => {
    const { icon, items, enabled } = this.viewModel;
    if (enabled === false) {
      return;
    }
    const size = this.size;
    this.menus.store?.present(this, anchorOfTap(event, { width: size, height: size }), { icon, iconSize: iconButtonIconSize(size) }, items);
  };

  onCreate(): void {
    // A menu does not outlast the page it was opened from.
    watchPartAway(this, () => this.menus.store?.dismiss(this));
  }

  onDestroy(): void {
    this.menus.store?.abandon(this);
  }

  onRender(): void {
    const { icon, accessibilityLabel, enabled, glassMaterial, theme } = this.viewModel;
    const menu = this.menus.read();
    const out = menu !== undefined && menu.source === this;
    // The glass looks like the button again long before it has come to rest and the button is there
    // in its place. A tap in that time finds nothing in here but this view, which turns the glass
    // round. It is there at all times, so that no tap is lost with the change from one to the other.
    <view accessibilityNavigation="passthrough" onTap={this.onTap}>
      <view opacity={out ? 0 : 1}>
        <GlassIconButton
          icon={icon}
          size={this.size}
          accessibilityLabel={accessibilityLabel}
          enabled={enabled}
          glassMaterial={glassMaterial}
          theme={theme}
          onTap={this.onTap}
        />
      </view>
    </view>;
  }
}
