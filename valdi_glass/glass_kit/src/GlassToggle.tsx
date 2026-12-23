import { Component } from 'valdi_core/src/Component';
import { PressableComponent } from './GlassPress';
import { touchExtension } from './GlassMetrics';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const TRACK_WIDTH = 52;
const TRACK_HEIGHT = 30;
const KNOB_SIZE = 26;
/** Width of the knob while a finger is on the switch: it stretches toward the other side. */
const PRESSED_KNOB_WIDTH = 32;
const KNOB_INSET = 2;
/** The touch area reaches this far above and below the track, making it the smallest touch target high. */
const TOUCH_EXTENSION = touchExtension(TRACK_HEIGHT);

export interface GlassToggleViewModel {
  value: boolean;
  onChange: (value: boolean) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
}

/** A capsule switch. The knob stretches under the finger and springs between its two positions. */
export class GlassToggle extends Component<GlassToggleViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { value, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassToggleSwitch value={value} theme={theme} accessibilityLabel={accessibilityLabel} onTap={this.onTap} />;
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
  onTap: () => void;
}

class GlassToggleSwitch extends PressableComponent<GlassToggleSwitchViewModel> {
  onRender(): void {
    const { value, theme, accessibilityLabel } = this.viewModel;
    const knobWidth = this.state.pressed ? PRESSED_KNOB_WIDTH : KNOB_SIZE;
    <view
      width={TRACK_WIDTH}
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={value ? theme.accent : theme.railFill}
      touchAreaExtensionTop={TOUCH_EXTENSION}
      touchAreaExtensionBottom={TOUCH_EXTENSION}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityStateSelected={value}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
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
