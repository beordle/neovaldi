import { StatefulComponent } from 'valdi_core/src/Component';
import { Device } from 'valdi_core/src/Device';
import {
  GlassDate,
  GlassDateLimits,
  GlassMonth,
  GlassWeekday,
  addToMonth,
  dateAfterKey,
  isDateUsable,
  isMonthInLimits,
  localDate,
  sameDate,
  weeksOfMonth,
} from './GlassDate';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GlassIcon } from './GlassIcon';
import { GlassKeyPress } from './GlassKeys';
import { GlassTask } from './GlassLifetime';
import { GLASS_METRICS, pillRadius, touchArea } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { followHostReducedMotion } from './GlassReducedMotion';
import { GlassPressable } from './GlassPressable';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, spacing, type } = GLASS_METRICS;

/** Diameter of a day. Off the scale: 9.5 units, which leaves seven of them their gaps in a narrow panel. */
const DAY_SIZE = 38;
const DAY_LABEL_WIDTH = 34;
const WEEK_HEIGHT = height.menuRow;
const WEEKDAYS_HEIGHT = 22;
const HEADER_HEIGHT = height.pill;
const ICON_SIZE = 18;
const DAYS_IN_WEEK = 7;
/** The most weeks a month is drawn in. */
/** How far to the side the days of a month just turned to start, in points. */
const TURN_TRAVEL = GLASS_METRICS.space(8);
const MAX_WEEKS = 6;
const CLEAR = 'rgba(0,0,0,0)';

export interface GlassCalendarViewModel extends GlassDateLimits {
  /** The day picked. Leave out while none is. */
  value?: GlassDate;
  /** Called with the day picked by a tap or a key, and only when it is another one. */
  onChange: (date: GlassDate) => void;
  /** The seven names over the columns, from Sunday whatever `weekStart` is. */
  weekdayLabels: readonly string[];
  /** The day a week begins with: 0 is Sunday, the default, 1 Monday. */
  weekStart?: GlassWeekday;
  /**
   * What a month is called. Given it, the calendar has a header with the name and a button to
   * each side of the month, and keeps the height of six weeks, so that it does not change size
   * from month to month. Without it the calendar shows the month of `value` and is as high as
   * that month's weeks.
   */
  monthTitle?: (month: GlassMonth) => string;
  /** What a screen reader calls the header's two buttons. Needed with `monthTitle`. */
  previousMonthLabel?: string;
  nextMonthLabel?: string;
  /** Marks a day as today with the accent's text colour. */
  today?: GlassDate;
  /** What the calendar picks, as a screen reader says it. */
  accessibilityLabel: string;
  /** How a screen reader says a day, which is the calendar's value. */
  describeDate: (date: GlassDate) => string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassCalendarState {
  /** The month the header's buttons went to, and the day picked then: another pick shows its own month. */
  browsed?: { month: GlassMonth; from: GlassDate | undefined };
  /** Which side a month just turned to comes in from: 1 the following one's, -1 the preceding one's, 0 once in place. */
  turned: number;
}

/** The height of a calendar that shows `weeks` weeks, and a header if it has one. */
export function calendarHeight(weeks: number, header = false): number {
  const grid = weeks * WEEK_HEIGHT + (weeks - 1) * spacing.rowGap;
  return (header ? HEADER_HEIGHT + spacing.cardGap : 0) + WEEKDAYS_HEIGHT + spacing.gap + grid;
}

/**
 * A month of days, one of which is picked and filled with the accent. It is flat, for a glass
 * surface, and as wide as its parent: 266 points is the least that holds seven days.
 *
 * To the keyboard and to a screen reader the days are one control with a value, as a slider is:
 * Tab stops at it once, and the keys move the pick itself (`dateAfterKey`), by a day, a week or
 * a month, past the days out of use and into the next month when they get there.
 */
export class GlassCalendar extends StatefulComponent<GlassCalendarViewModel, GlassCalendarState> {
  state: GlassCalendarState = { turned: 0 };

  private readonly turning = new GlassTask(this);

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keys = new GlassFocusKeys(press => this.onKey(press));
  /** The days as last rendered, by place, which the handlers below look themselves up in. */
  private places: Array<GlassDate | undefined> = [];
  private readonly dayHandlers = Array.from({ length: MAX_WEEKS * DAYS_IN_WEEK }, (_, place) => () => {
    const date = this.places[place];
    if (date !== undefined) {
      this.pick(date);
    }
  });

  /** Where the calendar starts when nothing is picked. */
  private startDate(): GlassDate {
    const { today, min, max } = this.viewModel;
    const start = today ?? localDate(new Date());
    if (isMonthInLimits(start, this.viewModel)) {
      return start;
    }
    return min ?? max ?? start;
  }

  private shownMonth(): GlassMonth {
    const { value } = this.viewModel;
    const { browsed } = this.state;
    if (browsed !== undefined && sameDate(browsed.from, value)) {
      return browsed.month;
    }
    const { year, month } = value ?? this.startDate();
    return { year, month };
  }

  private pick(date: GlassDate): void {
    if (!sameDate(date, this.viewModel.value)) {
      this.animate(GlassMotion.select, () => {
        this.viewModel.onChange(date);
      });
    }
  }

  /**
   * Turns to another month, whose days slide in from the side it lies on. A button calls this
   * inside its tap animation, where the days would spring to that side first; so the turn waits
   * until the tap is over, puts them there at once and lets them in from there.
   */
  private browse(months: number): void {
    this.turning.after(0, () => {
      this.setState({
        browsed: { month: addToMonth(this.shownMonth(), months), from: this.viewModel.value },
        turned: Math.sign(months),
      });
      this.animate(GlassMotion.open, () => {
        this.setState({ turned: 0 });
      });
    });
  }

  private onPrevious = (): void => this.browse(-1);
  private onNext = (): void => this.browse(1);

  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false) {
      return false;
    }
    const { value, weekStart } = this.viewModel;
    const { year, month } = this.shownMonth();
    // The keys go on from the pick if it shows, and into the month that shows if it does not.
    const from = value !== undefined && value.year === year && value.month === month ? value : undefined;
    const next = dateAfterKey(press, from ?? { year, month, day: 1 }, this.viewModel, weekStart);
    if (next === undefined) {
      return false;
    }
    const first = { year, month, day: 1 };
    this.pick(from === undefined && isDateUsable(first, this.viewModel) ? first : next);
    return true;
  }

  onRender(): void {
    const { value, weekdayLabels, monthTitle, accessibilityLabel, describeDate } = this.viewModel;
    const weekStart = this.viewModel.weekStart ?? 0;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const opacity = disabled ? theme.disabledOpacity : 1;
    const shown = this.shownMonth();
    const weeks = weeksOfMonth(shown, weekStart);
    this.places = ([] as Array<GlassDate | undefined>).concat(...weeks);
    const rows = monthTitle !== undefined ? MAX_WEEKS : weeks.length;
    <view flexDirection="column" width="100%" height={calendarHeight(rows, monthTitle !== undefined)}>
      {monthTitle !== undefined ? this.renderHeader(monthTitle(shown), shown, theme) : undefined}
      <view
        key="weekdays"
        flexDirection="row"
        justifyContent="space-between"
        height={WEEKDAYS_HEIGHT}
        marginBottom={spacing.gap}
        opacity={opacity}
      >
        {weekdayLabels.forEach((_, column) => {
          <label
            {...type.captionStrong}
            value={weekdayLabels[(column + weekStart) % DAYS_IN_WEEK]}
            textAlign="center"
            color={theme.secondaryText}
            width={DAY_SIZE}
          />;
        })}
      </view>
      <view
        key="days"
        ref={this.keys}
        flexDirection="column"
        width="100%"
        opacity={opacity}
        touchEnabled={!disabled}
        accessibilityCategory="input"
        accessibilityNavigation="leaf"
        accessibilityLabel={accessibilityLabel}
        accessibilityValue={value === undefined ? '' : describeDate(value)}
        accessibilityStateDisabled={disabled ? true : undefined}
      >
        <view
          flexDirection="column"
          width="100%"
          translationX={followHostReducedMotion().current ? 0 : this.state.turned * TURN_TRAVEL}
          opacity={this.state.turned === 0 ? 1 : 0}
        >
          {weeks.forEach((week, index) => {
            <view
              // The weeks of another month are other elements, so that no fill moves from day to day.
              key={`${shown.year}-${shown.month}-${index}`}
              flexDirection="row"
              justifyContent="space-between"
              height={WEEK_HEIGHT}
              marginBottom={index < weeks.length - 1 ? spacing.rowGap : 0}
            >
              {week.forEach((date, column) => {
                if (date === undefined) {
                  // A place outside the month only keeps the days in their columns.
                  <view key={`place${column}`} width={DAY_SIZE} height={DAY_SIZE} />;
                  return;
                }
                this.renderDay(date, index * DAYS_IN_WEEK + column, theme);
              })}
            </view>;
          })}
        </view>
      </view>
    </view>;
  }

  private renderDay(date: GlassDate, place: number, theme: GlassTheme): void {
    const { value, today, enabled } = this.viewModel;
    const picked = sameDate(date, value);
    const usable = isDateUsable(date, this.viewModel);
    <GlassPressable
      key={`day${date.day}`}
      width={DAY_SIZE}
      height={DAY_SIZE}
      borderRadius={pillRadius(DAY_SIZE)}
      {...touchArea(DAY_SIZE, DAY_SIZE)}
      backgroundColor={picked ? theme.accent : CLEAR}
      justifyContent="center"
      alignItems="center"
      // The days are one control, the grid: a press on one leaves the keyboard with it.
      accessibilityNavigation="ignored"
      // The days have all stepped back already when the calendar is out of use.
      enabled={usable || enabled === false}
      onTap={this.dayHandlers[place]}
    >
      <label
        {...(picked ? type.bodyStrong : type.body)}
        value={`${date.day}`}
        textAlign="center"
        color={picked ? theme.onAccent : sameDate(date, today) ? theme.accentText : theme.primaryText}
        width={DAY_LABEL_WIDTH}
      />
    </GlassPressable>;
  }

  private renderHeader(title: string, shown: GlassMonth, theme: GlassTheme): void {
    const { previousMonthLabel, nextMonthLabel, enabled } = this.viewModel;
    const rightToLeft = Device.isRTL();
    <view key="header" flexDirection="row" alignItems="center" height={HEADER_HEIGHT} marginBottom={spacing.cardGap}>
      {this.renderStep('previous', previousMonthLabel, rightToLeft, this.onPrevious, addToMonth(shown, -1), enabled !== false, theme)}
      <label
        {...type.headline}
        value={title}
        color={theme.primaryText}
        opacity={enabled === false ? theme.disabledOpacity : 1}
        textAlign="center"
        flexGrow={1}
        flexShrink={1}
      />
      {this.renderStep('next', nextMonthLabel, !rightToLeft, this.onNext, addToMonth(shown, 1), enabled !== false, theme)}
    </view>;
  }

  private renderStep(
    key: string,
    label: string | undefined,
    pointsRight: boolean,
    onTap: () => void,
    to: GlassMonth,
    enabled: boolean,
    theme: GlassTheme,
  ): void {
    <GlassPressable
      key={key}
      width={HEADER_HEIGHT}
      height={HEADER_HEIGHT}
      borderRadius={pillRadius(HEADER_HEIGHT)}
      {...touchArea(HEADER_HEIGHT, HEADER_HEIGHT)}
      backgroundColor={theme.controlFill}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel={label}
      enabled={enabled && isMonthInLimits(to, this.viewModel)}
      onTap={onTap}
    >
      <GlassIcon name={pointsRight ? 'chevronRight' : 'chevronLeft'} size={ICON_SIZE} color={theme.primaryText} />
    </GlassPressable>;
  }
}
