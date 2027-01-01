import { GlassColorPicker, colorPickerHeight } from 'glass_kit/src/GlassColorPicker';
import { GlassColorWell } from 'glass_kit/src/GlassColorWell';
import { GlassDate, GlassMonth } from 'glass_kit/src/GlassDate';
import { GlassDateField } from 'glass_kit/src/GlassDateField';
import { GLASS_CONTROL_SIZES, GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSearchField } from 'glass_kit/src/GlassSearchField';
import { GlassTime, clockText } from 'glass_kit/src/GlassTime';
import { GlassTimePicker, TIME_PICKER_HEIGHT } from 'glass_kit/src/GlassTimePicker';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { COLOR_PICKER_LABELS } from '../../gallery/PickerLabels';
import { SWATCH_COLORS } from '../../stores/SwatchStore';
import { SpecimenCase, SpecimenNote, SpecimenRow, noteHeight, rowsHeight } from './Specimen';

const { height } = GLASS_METRICS;
/** As wide as a panel that holds a picker, and no wider. */
const PICKER_MAX_WIDTH = 320;
const SWATCHES = SWATCH_COLORS.map(({ hex }) => hex);

// --- GlassColorPicker ---

const COLOR_PICKER_HEIGHT = colorPickerHeight(SWATCHES.length, true);

export const GLASS_COLOR_PICKER_SPECIMEN_HEIGHT = rowsHeight(COLOR_PICKER_HEIGHT);

interface ColorSpecimenState {
  color: string;
  opacity: number;
}

/** The picker with everything it can have: an opacity slider and colours of the app's own. */
export class GlassColorPickerSpecimen extends StatefulComponent<{}, ColorSpecimenState> {
  state: ColorSpecimenState = { color: '#0A84FF', opacity: 0.8 };

  private onColor = (color: string, opacity: number): void => {
    this.setState({ color, opacity });
  };

  onRender(): void {
    const { color, opacity } = this.state;
    <SpecimenRow height={COLOR_PICKER_HEIGHT} last={true}>
      <SpecimenCase caption={`${color} · ${Math.round(opacity * 100)}%`} height={COLOR_PICKER_HEIGHT} align="flex-start" last={true}>
        <layout width="100%" maxWidth={PICKER_MAX_WIDTH}>
          <GlassColorPicker value={color} opacity={opacity} onChange={this.onColor} swatches={SWATCHES} labels={COLOR_PICKER_LABELS} />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassColorWell ---

export const GLASS_COLOR_WELL_SPECIMEN_HEIGHT = rowsHeight(height.control);

/** The button opaque, with an opacity, and out of use. */
export class GlassColorWellSpecimen extends StatefulComponent<{}, { plain: string } & ColorSpecimenState> {
  state = { plain: '#30D158', color: '#FF2D55', opacity: 0.5 };

  private onPlain = (plain: string): void => {
    this.setState({ plain });
  };

  private onColor = (color: string, opacity: number): void => {
    this.setState({ color, opacity });
  };

  onRender(): void {
    const { plain, color, opacity } = this.state;
    <SpecimenRow height={height.control} last={true}>
      <SpecimenCase caption={plain} height={height.control} align="flex-start">
        <GlassColorWell value={plain} onChange={this.onPlain} labels={COLOR_PICKER_LABELS} accessibilityLabel="目录样品：颜色" />
      </SpecimenCase>
      <SpecimenCase caption={`opacity=${opacity}`} height={height.control} align="flex-start">
        <GlassColorWell
          value={color}
          opacity={opacity}
          onChange={this.onColor}
          swatches={SWATCHES}
          labels={COLOR_PICKER_LABELS}
          accessibilityLabel="目录样品：带不透明度的颜色"
        />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={height.control} align="flex-start" last={true}>
        <GlassColorWell value={plain} enabled={false} onChange={this.onPlain} labels={COLOR_PICKER_LABELS} accessibilityLabel="目录样品：停用的颜色" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassTimePicker ---

export const GLASS_TIME_PICKER_SPECIMEN_HEIGHT = rowsHeight(TIME_PICKER_HEIGHT, TIME_PICKER_HEIGHT);

const HALVES = ['上午', '下午'] as const;

/** Hours to 24 and every minute, and hours to 12 with a step of five minutes. */
export class GlassTimePickerSpecimen extends StatefulComponent<{}, { long: GlassTime; short: GlassTime }> {
  state = { long: { hour: 9, minute: 41 }, short: { hour: 20, minute: 15 } };

  private onLong = (long: GlassTime): void => {
    this.setState({ long });
  };

  private onShort = (short: GlassTime): void => {
    this.setState({ short });
  };

  onRender(): void {
    const { long, short } = this.state;
    <SpecimenRow height={TIME_PICKER_HEIGHT}>
      <SpecimenCase caption={`24 小时 · ${clockText(long)}`} height={TIME_PICKER_HEIGHT} align="flex-start" last={true}>
        <layout width="100%" maxWidth={PICKER_MAX_WIDTH}>
          <GlassTimePicker value={long} onChange={this.onLong} hourLabel="目录样品：时" minuteLabel="目录样品：分" />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TIME_PICKER_HEIGHT} last={true}>
      <SpecimenCase caption={`hourCycle=12 · minuteStep=5 · ${clockText(short)}`} height={TIME_PICKER_HEIGHT} align="flex-start" last={true}>
        <layout width="100%" maxWidth={PICKER_MAX_WIDTH}>
          <GlassTimePicker
            value={short}
            onChange={this.onShort}
            hourCycle={12}
            minuteStep={5}
            periodLabels={HALVES}
            periodFirst={true}
            hourLabel="目录样品：十二小时制的时"
            minuteLabel="目录样品：每五分钟"
            periodLabel="目录样品：上下午"
          />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassDateField ---

export const GLASS_DATE_FIELD_SPECIMEN_HEIGHT = rowsHeight(height.control, height.control, height.control);

const WEEKDAYS = ['日', '一', '二', '三', '四', '五', '六'];

interface DateFieldSpecimenState {
  date?: GlassDate;
  time: GlassTime;
}

/** The field of a day, of a time, and of both. */
export class GlassDateFieldSpecimen extends StatefulComponent<{}, DateFieldSpecimenState> {
  state: DateFieldSpecimenState = { time: { hour: 9, minute: 30 } };

  private onDate = (date: GlassDate): void => {
    this.setState({ date });
  };

  private onTime = (time: GlassTime): void => {
    this.setState({ time });
  };

  private monthTitle = ({ year, month }: GlassMonth): string => `${year} 年 ${month} 月`;
  private describe = ({ year, month, day }: GlassDate): string => `${year} 年 ${month} 月 ${day} 日`;

  onRender(): void {
    const { date, time } = this.state;
    const calendar = {
      value: date,
      onChange: this.onDate,
      weekStart: 1 as const,
      weekdayLabels: WEEKDAYS,
      monthTitle: this.monthTitle,
      previousMonthLabel: '上个月',
      nextMonthLabel: '下个月',
      accessibilityLabel: '日期',
      describeDate: this.describe,
    };
    const clock = { value: time, onChange: this.onTime, minuteStep: 5, hourLabel: '时', minuteLabel: '分' };
    const day = date === undefined ? undefined : this.describe(date);
    <SpecimenRow height={height.control}>
      <SpecimenCase caption="calendar" height={height.control} last={true}>
        <GlassDateField text={day} placeholder="选择日期" calendar={calendar} accessibilityLabel="目录样品：日期字段" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.control}>
      <SpecimenCase caption="clock" height={height.control}>
        <GlassDateField text={clockText(time)} clock={clock} accessibilityLabel="目录样品：时间字段" />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={height.control} last={true}>
        <GlassDateField text={clockText(time)} clock={clock} enabled={false} accessibilityLabel="目录样品：停用的时间字段" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.control} last={true}>
      <SpecimenCase caption="calendar + clock" height={height.control} last={true}>
        <GlassDateField
          text={day === undefined ? undefined : `${day} ${clockText(time)}`}
          placeholder="选择日期和时间"
          calendar={calendar}
          clock={clock}
          accessibilityLabel="目录样品：日期和时间字段"
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSearchField ---

const SEARCH_HEIGHT = GLASS_CONTROL_SIZES.textField.height;

export const GLASS_SEARCH_FIELD_SPECIMEN_HEIGHT = rowsHeight(SEARCH_HEIGHT, SEARCH_HEIGHT, SEARCH_HEIGHT);

/** The field on the wallpaper as glass, with results on their way, and out of use. */
export class GlassSearchFieldSpecimen extends StatefulComponent<{}, { text: string; word: string }> {
  state = { text: '', word: '液态玻璃' };

  private onText = (text: string): void => {
    this.setState({ text });
  };

  private onWord = (word: string): void => {
    this.setState({ word });
  };

  onRender(): void {
    const { text, word } = this.state;
    <SpecimenRow height={SEARCH_HEIGHT}>
      <SpecimenCase caption="没有文字" height={SEARCH_HEIGHT} last={true}>
        <GlassSearchField value={text} onChange={this.onText} placeholder="搜索" clearLabel="目录样品：清空一" accessibilityLabel="目录样品：搜索" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={SEARCH_HEIGHT}>
      <SpecimenCase caption="busy=true" height={SEARCH_HEIGHT} last={true}>
        <GlassSearchField value={word} onChange={this.onWord} busy={true} placeholder="搜索" clearLabel="目录样品：清空二" accessibilityLabel="目录样品：正在搜索" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={SEARCH_HEIGHT} last={true}>
      <SpecimenCase caption="enabled=false" height={SEARCH_HEIGHT} last={true}>
        <GlassSearchField value={word} onChange={this.onWord} enabled={false} clearLabel="目录样品：清空三" accessibilityLabel="目录样品：停用的搜索" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPanelHost ---

const PANEL_HOST_NOTE = [
  '没有自己的样子：打开上面的颜色按钮或日期字段，',
  '挂在它下面的面板就是它画的。整个应用一个。',
];

export const GLASS_PANEL_HOST_SPECIMEN_HEIGHT = noteHeight(PANEL_HOST_NOTE.length);

/** The host draws for the fields; its specimen is any of theirs. */
export class GlassPanelHostSpecimen extends Component<{}> {
  onRender(): void {
    <SpecimenNote lines={PANEL_HOST_NOTE} />;
  }
}
