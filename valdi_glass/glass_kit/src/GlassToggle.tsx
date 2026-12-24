import { Component } from 'valdi_core/src/Component';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { DragGesture, DragRelease, DragSample } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { clamp } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { GlassMotion } from './GlassMotion';
import { PressState, PressableComponent } from './GlassPress';
import { GLASS_CONTROL_SIZES, touchExtension } from './GlassMetrics';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { toggleAfter } from './GlassValueKeys';

const { width: TRACK_WIDTH, height: TRACK_HEIGHT, knobInset: KNOB_INSET } = GLASS_CONTROL_SIZES.toggle;
const KNOB_SIZE = TRACK_HEIGHT - KNOB_INSET * 2;
/** Width of the knob while a finger is on the switch: it stretches toward the other side. */
const PRESSED_KNOB_WIDTH = GLASS_CONTROL_SIZES.toggle.pressedKnobWidth;
/** How far the finger drags the knob from one side to the other. */
const KNOB_TRAVEL = TRACK_WIDTH - PRESSED_KNOB_WIDTH - KNOB_INSET * 2;
/** The touch area reaches this far above and below the track, making it the smallest touch target high. */
const TOUCH_EXTENSION = touchExtension(TRACK_HEIGHT);

export interface GlassToggleViewModel {
  value: boolean;
  onChange: (value: boolean) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
}

/**
 * A capsule switch. The knob stretches under the finger and springs between its two positions;
 * dragged sideways it follows the finger, and goes on to the side it is left on.
 * With keyboard focus, Enter and the space bar flip it, and the arrows set it: the one that
 * points the way the layout runs, or up, turns it on, the other two off.
 */
export class GlassToggle extends Component<GlassToggleViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { value, accessibilityLabel, enabled } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassToggleSwitch value={value} theme={theme} accessibilityLabel={accessibilityLabel} enabled={enabled !== false} onTap={this.onTap} />;
  }

  /** Runs inside the tap animation of the switch, so the knob springs across. */
  private onTap = (): void => {
    this.viewModel.onChange(!this.viewModel.value);
  };
}

interface GlassToggleSwitchViewModel {
  value: boolean;
  theme: GlassTheme;
  accessibilityLabel: string;
  enabled: boolean;
  onTap: () => void;
}

interface ToggleSwitchState extends PressState {
  /** Where the finger holds the knob, from 0 (off) to 1 (on); undefined while it rests. */
  knob?: number;
}

class GlassToggleSwitch extends PressableComponent<GlassToggleSwitchViewModel, ToggleSwitchState> {
  /** Where the knob was when the drag began. */
  private knobAtBegin = 0;

  // Begins only once the finger moves sideways, so that a tap stays a tap and a page still scrolls.
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    enabled: () => this.viewModel.enabled,
    onBegin: () => {
      this.knobAtBegin = this.viewModel.value ? 1 : 0;
      this.setState({ knob: this.knobAtBegin });
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  private onDragMove(sample: DragSample): void {
    const knob = clamp(this.knobAtBegin + sample.deltaX / KNOB_TRAVEL, 0, 1);
    if (knob >= 0.5 !== (this.state.knob ?? this.knobAtBegin) >= 0.5) {
      // The track changes colour as the knob crosses the middle; that springs, the knob follows on.
      this.animate(GlassMotion.select, () => {
        this.setState({ knob });
      });
    } else {
      this.setState({ knob });
    }
  }

  /** Runs inside the settle animation: the knob goes on to the side it was left on, or flicked to. */
  private onDragEnd(release: DragRelease): void {
    const { knob } = this.state;
    this.setState({ knob: undefined });
    if (knob !== undefined && knob + release.flickX / KNOB_TRAVEL >= 0.5 !== this.viewModel.value) {
      this.viewModel.onTap();
    }
  }

  private onSwitchTouchStart = (event: TouchEvent): void => {
    this.drag.handlers.onTouchStart?.(event);
    this.onPressStart(event);
  };

  private onSwitchTouchEnd = (event: TouchEvent): void => {
    this.drag.handlers.onTouchEnd?.(event);
    this.onPressEnd(event);
  };

  protected get pressEnabled(): boolean {
    return this.viewModel.enabled;
  }

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));

  /** A key pressed while the switch has keyboard focus. */
  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || !this.viewModel.enabled) {
      return false;
    }
    const on = toggleAfter(press);
    if (on === undefined) {
      return false;
    }
    if (on !== this.viewModel.value) {
      this.animate(GlassMotion.select, () => {
        this.viewModel.onTap();
      });
    }
    return true;
  }

  onRender(): void {
    const { value, theme, accessibilityLabel, enabled } = this.viewModel;
    const { pressed, knob } = this.state;
    const held = knob !== undefined;
    const knobWidth = pressed || held ? PRESSED_KNOB_WIDTH : KNOB_SIZE;
    const position = knob ?? (value ? 1 : 0);
    <view
      width={TRACK_WIDTH}
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={position >= 0.5 ? theme.accent : theme.railFill}
      touchAreaExtensionTop={TOUCH_EXTENSION}
      touchAreaExtensionBottom={TOUCH_EXTENSION}
      ref={this.keys}
      accessibilityCategory="checkbox"
      accessibilityLabel={accessibilityLabel}
      accessibilityStateSelected={value}
      accessibilityStateDisabled={enabled ? undefined : true}
      opacity={enabled ? undefined : theme.disabledOpacity}
      onTouchStart={enabled ? this.onSwitchTouchStart : undefined}
      onTouchEnd={enabled ? this.onSwitchTouchEnd : undefined}
      onDrag={enabled ? this.drag.handlers.onDrag : undefined}
      onDragPredicate={enabled ? this.drag.handlers.onDragPredicate : undefined}
      onTap={enabled ? this.onPressTap : undefined}
    >
      <OpticalView
        position="absolute"
        left={KNOB_INSET + position * (TRACK_WIDTH - knobWidth - KNOB_INSET * 2)}
        top={KNOB_INSET}
        width={knobWidth}
        height={KNOB_SIZE}
        borderRadius={KNOB_SIZE / 2}
        backgroundColor={theme.thumbFill}
        boxShadow={theme.knobShadow}
      />
    </view>;
  }
}
