import { Component } from 'valdi_core/src/Component';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { ClockRows, GlassHourCycle, GlassTime, clockRowsOf, hourTitles, minuteTitles, sameTime, timeAfterTurn } from './GlassTime';
import { GlassWheelPicker, WHEEL_PICKER_HEIGHT } from './GlassWheelPicker';

const { spacing } = GLASS_METRICS;

export interface GlassTimePickerViewModel {
  value: GlassTime;
  /** Called with the time once a wheel comes to rest on another row. */
  onChange: (value: GlassTime) => void;
  /** 24, the default, or 12, which adds a wheel for the half of the day and needs `periodLabels`. */
  hourCycle?: GlassHourCycle;
  /** The minutes between one row and the next, a divisor of 60. Defaults to 1. */
  minuteStep?: number;
  /** What the halves of the day are called, the one before noon first. */
  periodLabels?: readonly [string, string];
  /** Whether the half of the day stands before the hour, as in Chinese. Defaults to false. */
  periodFirst?: boolean;
  /** What a screen reader calls the wheels. */
  hourLabel: string;
  minuteLabel: string;
  /** Needed with `periodLabels`. */
  periodLabel?: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/** The height of a time picker: its wheels'. */
export const TIME_PICKER_HEIGHT = WHEEL_PICKER_HEIGHT;

/**
 * Picks a time of day with a wheel for the hour and one for the minute, and one for the half of
 * the day where hours are counted twice. It is flat, for a glass surface, and as wide as its
 * parent. A time whose minute is between two rows is shown on the nearer and stays what it is
 * until the minutes are turned.
 */
export class GlassTimePicker extends Component<GlassTimePickerViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private hours: { cycle: GlassHourCycle; titles: string[] } = { cycle: 24, titles: hourTitles(24) };
  private minutes: { step: number; titles: string[] } = { step: 1, titles: minuteTitles(1) };

  private get cycle(): GlassHourCycle {
    return this.viewModel.hourCycle ?? 24;
  }

  private get step(): number {
    return Math.max(1, Math.round(this.viewModel.minuteStep ?? 1));
  }

  private turn(rows: Partial<ClockRows>): void {
    const { value, onChange } = this.viewModel;
    const next = timeAfterTurn(value, rows, this.cycle, this.step);
    if (!sameTime(next, value)) {
      onChange(next);
    }
  }

  private onHour = (hour: number): void => this.turn({ hour });
  private onMinute = (minute: number): void => this.turn({ minute });
  private onPeriod = (period: number): void => this.turn({ period });

  onRender(): void {
    const { value, periodLabels, periodFirst, hourLabel, minuteLabel, periodLabel, enabled } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const { cycle, step } = this;
    if (this.hours.cycle !== cycle) {
      this.hours = { cycle, titles: hourTitles(cycle) };
    }
    if (this.minutes.step !== step) {
      this.minutes = { step, titles: minuteTitles(step) };
    }
    const rows = clockRowsOf(value, cycle, step);
    const wheel = (key: string, options: readonly string[], row: number, onChange: (row: number) => void, label: string, last: boolean): void => {
      <layout key={key} flexGrow={1} flexShrink={1} flexBasis={0} marginRight={last ? 0 : spacing.gap}>
        <GlassWheelPicker options={options} selectedIndex={row} onChange={onChange} accessibilityLabel={label} enabled={enabled} theme={theme} />
      </layout>;
    };
    const halves = cycle === 12 && periodLabels !== undefined ? periodLabels : undefined;
    // A clock reads from the left in either layout direction.
    <layout direction="ltr" flexDirection="row" width="100%" height={TIME_PICKER_HEIGHT}>
      {halves !== undefined && periodFirst ? wheel('period', halves, rows.period, this.onPeriod, periodLabel ?? '', false) : undefined}
      {wheel('hour', this.hours.titles, rows.hour, this.onHour, hourLabel, false)}
      {wheel('minute', this.minutes.titles, rows.minute, this.onMinute, minuteLabel, halves === undefined || periodFirst === true)}
      {halves !== undefined && !periodFirst ? wheel('period', halves, rows.period, this.onPeriod, periodLabel ?? '', true) : undefined}
    </layout>;
  }
}
