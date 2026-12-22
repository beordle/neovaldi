import { Component } from 'valdi_core/src/Component';
import { GlassMotion } from './GlassMotion';
import { OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const TRACK_WIDTH = 52;
const TRACK_HEIGHT = 30;
const KNOB_SIZE = 26;
const KNOB_INSET = 2;
const ON_COLOR = '#34C759';

export interface GlassToggleViewModel {
  value: boolean;
  onChange: (value: boolean) => void;
  theme: GlassTheme;
  accessibilityLabel?: string;
}

/** A capsule switch. The knob springs between its two positions. */
export class GlassToggle extends Component<GlassToggleViewModel> {
  onRender(): void {
    const { value, theme, accessibilityLabel } = this.viewModel;
    <view
      width={TRACK_WIDTH}
      height={TRACK_HEIGHT}
      borderRadius={TRACK_HEIGHT / 2}
      backgroundColor={value ? ON_COLOR : theme.controlFill}
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityStateSelected={value}
      onTap={this.onTap}
    >
      <OpticalView
        position="absolute"
        left={value ? TRACK_WIDTH - KNOB_SIZE - KNOB_INSET : KNOB_INSET}
        top={KNOB_INSET}
        width={KNOB_SIZE}
        height={KNOB_SIZE}
        borderRadius={KNOB_SIZE / 2}
        backgroundColor="#FFFFFF"
      />
    </view>;
  }

  private onTap = (): void => {
    this.animate(GlassMotion.select, () => {
      this.viewModel.onChange(!this.viewModel.value);
    });
  };
}
