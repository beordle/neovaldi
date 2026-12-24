import { StatefulComponent } from 'valdi_core/src/Component';
import { CompositorLayer } from './GlassAttributes';
import { FOCUS_RING_WIDTH, GlassFocusFrame, GlassFocusStore, focusRingGeometry, followHostFocus } from './GlassFocus';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassFocusRingViewModel {
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** The focus to draw. Defaults to the app's own, `glassFocus`. */
  store?: GlassFocusStore;
  /**
   * The compositor layer the ring is drawn on. Defaults to `overlay`, the topmost, so that the
   * ring also shows around a control of a sheet or an alert.
   */
  compositorLayer?: CompositorLayer;
}

interface GlassFocusRingState {
  frame?: GlassFocusFrame;
}

/**
 * The keyboard focus ring: a ring in the theme's `focusRing` colour around whichever control
 * has keyboard focus, in the control's own shape. An app mounts one, as the last child of the
 * element that fills its root (the ring is placed from the root's top left), and nothing else:
 * no control draws focus itself.
 *
 *     <view width="100%" height="100%">
 *       ...the app...
 *       <GlassFocusRing />
 *     </view>
 *
 * It shows while focus was moved by a key (Tab, Shift+Tab) or by a screen reader, and not after
 * a press of the pointer, as a browser's `:focus-visible` does. It takes no touches and draws
 * nothing while no control shows focus. A text field being edited shows its own focus and gets
 * no ring.
 */
export class GlassFocusRing extends StatefulComponent<GlassFocusRingViewModel, GlassFocusRingState> {
  state: GlassFocusRingState = {};

  private readonly themeSource = new GlassThemeSource(this);

  onCreate(): void {
    // A ring given a store of its own draws what that store is told; only the app's is the host's.
    const store = this.viewModel.store ?? followHostFocus();
    this.state = { frame: store.current };
    this.registerDisposable(
      store.subscribe(() => {
        if (!this.isDestroyed()) {
          // Not animated: the ring is where the control is in the same frame, also while it scrolls.
          this.setState({ frame: store.current });
        }
      }),
    );
  }

  onRender(): void {
    const { frame } = this.state;
    if (frame === undefined) {
      return;
    }
    const ring = focusRingGeometry(frame);
    // The host says where the control is counted from the left; in a right-to-left app `left`
    // would count from the right.
    <layout direction="ltr" position="absolute" left={0} top={0} width="100%" height="100%">
      <OpticalView
        compositorLayer={this.viewModel.compositorLayer ?? 'overlay'}
        position="absolute"
        left={ring.left}
        top={ring.top}
        width={ring.width}
        height={ring.height}
        touchEnabled={false}
        accessibilityNavigation="ignored"
      >
        <view
          width="100%"
          height="100%"
          borderRadius={ring.borderRadius}
          borderWidth={FOCUS_RING_WIDTH}
          borderColor={this.themeSource.resolve(this.viewModel.theme).focusRing}
          touchEnabled={false}
        />
      </OpticalView>
    </layout>;
  }
}
