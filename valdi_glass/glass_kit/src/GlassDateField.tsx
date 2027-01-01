import { Component } from 'valdi_core/src/Component';
import { GlassCalendar, GlassCalendarViewModel, calendarHeight } from './GlassCalendar';
import { GlassIcon } from './GlassIcon';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassPanelOpener } from './GlassPanelOpener';
import { GlassPressable } from './GlassPressable';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { GlassTimePicker, GlassTimePickerViewModel, TIME_PICKER_HEIGHT } from './GlassTimePicker';

const { height, spacing, type } = GLASS_METRICS;
const FIELD_HEIGHT = height.control;
const ICON_SIZE = 16;
/** Seven days with their gaps. */
const CALENDAR_WIDTH = GLASS_METRICS.space(70);
const CLOCK_WIDTH = GLASS_METRICS.space(50);

export interface GlassDateFieldViewModel {
  /** The date, the time or both as the app writes them. Leave out while nothing is picked. */
  text?: string;
  /** Shown while nothing is picked. */
  placeholder?: string;
  /** The calendar the field opens. Leave out for a field that picks a time only. */
  calendar?: Omit<GlassCalendarViewModel, 'theme' | 'enabled'>;
  /** The clock the field opens, under the calendar if it has one. Leave out for a field that picks a day only. */
  clock?: Omit<GlassTimePickerViewModel, 'theme' | 'enabled'>;
  /** What the field is for, as a screen reader says it. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Defaults to `'100%'`. */
  width?: number | string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. The panel takes the theme around the host. */
  theme?: GlassTheme;
}

/**
 * A field that shows a day, a time or both, and opens a `GlassCalendar`, a `GlassTimePicker` or
 * the one over the other to change it. A field of a day alone closes when a day is picked; one
 * with a clock stays open until it is dismissed. It is flat, for a glass surface; what it opens
 * is in the app's one panel, which needs a `GlassPanelProvider` and a `GlassPanelHost`.
 */
export class GlassDateField extends Component<GlassDateFieldViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private readonly panel = new GlassPanelOpener(this, {
    panelSize: () => {
      const { calendar, clock } = this.viewModel;
      const days = calendar === undefined ? 0 : calendarHeight(6, calendar.monthTitle !== undefined);
      const gap = calendar !== undefined && clock !== undefined ? spacing.cardGap : 0;
      return {
        width: calendar === undefined ? CLOCK_WIDTH : CALENDAR_WIDTH,
        height: days + gap + (clock === undefined ? 0 : TIME_PICKER_HEIGHT),
      };
    },
    renderPanel: theme => {
      const { calendar, clock } = this.viewModel;
      if (calendar !== undefined) {
        <GlassCalendar key="calendar" {...calendar} onChange={this.onDate} theme={theme} />;
      }
      if (clock !== undefined) {
        <layout key="clock" width="100%" marginTop={calendar === undefined ? 0 : spacing.cardGap}>
          <GlassTimePicker {...clock} theme={theme} />
        </layout>;
      }
    },
  });

  private onDate: GlassCalendarViewModel['onChange'] = date => {
    const { calendar, clock } = this.viewModel;
    calendar?.onChange(date);
    if (clock === undefined) {
      this.panel.close();
    }
  };

  onViewModelUpdate(): void {
    this.panel.changed(this.viewModel.enabled !== false);
  }

  onRender(): void {
    const { text, placeholder, calendar, accessibilityLabel, enabled, width } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassPressable
      width={width ?? '100%'}
      height={FIELD_HEIGHT}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      backgroundColor={theme.controlFill}
      flexDirection="row"
      alignItems="center"
      paddingLeft={spacing.cardPadding}
      paddingRight={spacing.cardPadding}
      enabled={enabled}
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={text ?? placeholder ?? ''}
      onLayout={this.panel.onLayout}
      onTap={this.panel.onTap}
    >
      <label
        {...type.item}
        value={text ?? placeholder ?? ''}
        color={text === undefined ? theme.secondaryText : theme.primaryText}
        numberOfLines={1}
        flexGrow={1}
        flexShrink={1}
      />
      <GlassIcon name={calendar === undefined ? 'clock' : 'calendar'} size={ICON_SIZE} color={theme.secondaryText} marginLeft={spacing.gap} />
    </GlassPressable>;
  }
}
