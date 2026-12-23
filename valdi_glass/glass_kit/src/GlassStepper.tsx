import { Component } from 'valdi_core/src/Component';
import { steppedValue } from './GlassGeometry';
import { GlassIcon } from './GlassIcon';
import { GLASS_METRICS, pillRadius, touchArea } from './GlassMetrics';
import { GlassPlatter } from './GlassPlatter';
import { GlassPressable } from './GlassPressable';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** Thickness of the line between the two halves, and its height. */
const DIVIDER_WIDTH = 1;
const DIVIDER_HEIGHT = GLASS_METRICS.space(5);
const ICON_SIZE = 20;

export interface GlassStepperViewModel {
  value: number;
  /** Called with the next value when a half is tapped, and only when that is another value. */
  onChange: (value: number) => void;
  /** The least and the most the value steps to. Default to 0 and 100. */
  min?: number;
  max?: number;
  /** How far one tap moves the value. Defaults to 1. */
  step?: number;
  /** What a screen reader says of each half: the control has no text of its own. */
  decrementLabel: string;
  incrementLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A pill of two halves that step a value down and up. It is flat, for a glass surface. The half
 * that would take the value past its end is out of use.
 */
export class GlassStepper extends Component<GlassStepperViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private next(steps: number): number {
    const { value, min, max, step } = this.viewModel;
    return steppedValue(value, steps, min ?? 0, max ?? 100, step);
  }

  private step(steps: number): void {
    const next = this.next(steps);
    if (next !== this.viewModel.value) {
      this.viewModel.onChange(next);
    }
  }

  private onDecrement = (): void => this.step(-1);
  private onIncrement = (): void => this.step(1);

  onRender(): void {
    const { value, decrementLabel, incrementLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const enabled = this.viewModel.enabled !== false;
    const { height } = GLASS_METRICS;
    <GlassPlatter
      width={height.control * 2 + DIVIDER_WIDTH}
      height={height.compact}
      borderRadius={pillRadius(height.compact)}
      fillColor={theme.controlFill}
      flexDirection="row"
      alignItems="center"
    >
      <GlassPressable
        width={height.control}
        height={height.compact}
        {...touchArea(height.control, height.compact)}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={decrementLabel}
        enabled={enabled && this.next(-1) !== value}
        onTap={this.onDecrement}
      >
        <GlassIcon name="minus" size={ICON_SIZE} color={theme.primaryText} />
      </GlassPressable>
      <view width={DIVIDER_WIDTH} height={DIVIDER_HEIGHT} backgroundColor={theme.separator} />
      <GlassPressable
        width={height.control}
        height={height.compact}
        {...touchArea(height.control, height.compact)}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={incrementLabel}
        enabled={enabled && this.next(1) !== value}
        onTap={this.onIncrement}
      >
        <GlassIcon name="plus" size={ICON_SIZE} color={theme.primaryText} />
      </GlassPressable>
    </GlassPlatter>;
  }
}
