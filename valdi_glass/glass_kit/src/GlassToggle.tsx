import { Component } from 'valdi_core/src/Component';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GlassKeyPress } from './GlassKeys';
import { GlassMotion } from './GlassMotion';
import { PressableComponent } from './GlassPress';
import { GLASS_CONTROL_SIZES, touchExtension } from './GlassMetrics';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { toggleAfter } from './GlassValueKeys';

const { width: TRACK_WIDTH, height: TRACK_HEIGHT, knobInset: KNOB_INSET } = GLASS_CONTROL_SIZES.toggle;
const KNOB_SIZE = TRACK_HEIGHT - KNOB_INSET * 2;
/** Width of the knob while a finger is on the switch: it stretches toward the other side. */
const PRESSED_KNOB_WIDTH = GLASS_CONTROL_SIZES.toggle.pressedKnobWidth;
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
 * A capsule switch. The knob stretches under the finger and springs between its two positions.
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

class GlassToggleSwitch extends PressableComponent<GlassToggleSwitchViewModel> {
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
    const knobWidth = this.state.pressed ? PRESSED_KNOB_WIDTH : KNOB_SIZE;
    <view
      width={TRACK_WIDTH}
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={value ? theme.accent : theme.railFill}
      touchAreaExtensionTop={TOUCH_EXTENSION}
      touchAreaExtensionBottom={TOUCH_EXTENSION}
      ref={this.keys}
      accessibilityCategory="checkbox"
      accessibilityLabel={accessibilityLabel}
      accessibilityStateSelected={value}
      accessibilityStateDisabled={enabled ? undefined : true}
      opacity={enabled ? undefined : theme.disabledOpacity}
      onTouchStart={enabled ? this.onPressStart : undefined}
      onTouchEnd={enabled ? this.onPressEnd : undefined}
      onTap={enabled ? this.onPressTap : undefined}
    >
      <OpticalView
        position="absolute"
        left={value ? TRACK_WIDTH - knobWidth - KNOB_INSET : KNOB_INSET}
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
