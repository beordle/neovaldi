import { GlassCalendar, calendarHeight } from 'glass_kit/src/GlassCalendar';
import { GlassCapsuleSlider } from 'glass_kit/src/GlassCapsuleSlider';
import { GlassChip } from 'glass_kit/src/GlassChip';
import { GlassDate, GlassMonth, weekdayOf } from 'glass_kit/src/GlassDate';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassLoupeSlider } from 'glass_kit/src/GlassLoupeSlider';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassMenuButton } from 'glass_kit/src/GlassMenuButton';
import { GlassMenuItem } from 'glass_kit/src/GlassMenuStore';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassRangeSlider } from 'glass_kit/src/GlassRangeSlider';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { GlassSelect } from 'glass_kit/src/GlassSelect';
import { GlassSelectOption } from 'glass_kit/src/GlassSelectStore';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { GlassStepper } from 'glass_kit/src/GlassStepper';
import { GlassTextArea } from 'glass_kit/src/GlassTextArea';
import { GlassTextField } from 'glass_kit/src/GlassTextField';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { GlassWheelPicker } from 'glass_kit/src/GlassWheelPicker';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height } = GLASS_METRICS;

/** Height of the row a slider or a switch is shown in: a control's, whatever the control draws of it. */
const CONTROL_ROW_HEIGHT = height.control;
/** Height of a text field, which the kit draws at one size. */
const TEXT_FIELD_HEIGHT = GLASS_CONTROL_SIZES.textField.height;

function percent(value: number): string {
  return `${Math.round(value * 100)}%`;
}

// --- GlassToggle ---

export const GLASS_TOGGLE_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT);

interface ToggleSpecimenState {
  first: boolean;
  second: boolean;
}

/** The switch, off and on, and each of the two out of use. */
export class GlassToggleSpecimen extends StatefulComponent<{}, ToggleSpecimenState> {
  state: ToggleSpecimenState = { first: false, second: true };

  private onFirst = (value: boolean): void => {
    this.setState({ first: value });
  };

  private onSecond = (value: boolean): void => {
    this.setState({ second: value });
  };

  onRender(): void {
    const { first, second } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase caption={`value=${first}`} height={CONTROL_ROW_HEIGHT} align="flex-start">
        <GlassToggle value={first} onChange={this.onFirst} accessibilityLabel="目录样品开关一" />
      </SpecimenCase>
      <SpecimenCase caption={`value=${second}`} height={CONTROL_ROW_HEIGHT} align="flex-start">
        <GlassToggle value={second} onChange={this.onSecond} accessibilityLabel="目录样品开关二" />
      </SpecimenCase>
      <SpecimenCase caption="停用·关" height={CONTROL_ROW_HEIGHT} align="flex-start">
        <GlassToggle value={false} enabled={false} onChange={this.onFirst} accessibilityLabel="目录样品：停用的关着的开关" />
      </SpecimenCase>
      <SpecimenCase caption="停用·开" height={CONTROL_ROW_HEIGHT} align="flex-start" last={true}>
        <GlassToggle value={true} enabled={false} onChange={this.onSecond} accessibilityLabel="目录样品：停用的开着的开关" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSlider ---

export const GLASS_SLIDER_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT);

interface SliderSpecimenState {
  continuous: number;
  stepped: number;
  /** How many times a finger has lifted off the first slider. */
  commits: number;
}

/** The capsule slider, continuous, in steps, and out of use. Its upright sibling is `GlassCapsuleSlider`. */
export class GlassSliderSpecimen extends StatefulComponent<{}, SliderSpecimenState> {
  state: SliderSpecimenState = { continuous: 0.62, stepped: 0.5, commits: 0 };

  private onContinuous = (value: number): void => {
    this.setState({ continuous: value });
  };

  private onCommit = (): void => {
    this.setState({ commits: this.state.commits + 1 });
  };

  private onStepped = (value: number): void => {
    this.setState({ stepped: value });
  };

  onRender(): void {
    const { continuous, stepped, commits } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption={`连续 · ${percent(continuous)} · onCommit ${commits} 次`} height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassSlider value={continuous} onChange={this.onContinuous} onCommit={this.onCommit} accessibilityLabel="目录样品：连续滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption={`step=0.25 · ${percent(stepped)}`} height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassSlider value={stepped} step={0.25} onChange={this.onStepped} accessibilityLabel="目录样品：步进滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase caption="enabled=false" height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassSlider value={0.62} enabled={false} onChange={this.onContinuous} accessibilityLabel="目录样品：停用的滑块" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassRangeSlider ---

/** The wider of the two smallest spans shown. */
const WIDE_MINIMUM_SPAN = 0.4;

export const GLASS_RANGE_SLIDER_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT);

interface RangeSpecimenState {
  lower: number;
  upper: number;
  wideLower: number;
  wideUpper: number;
}

/** The two-thumb slider with its default smallest span, with a wider one, and out of use. */
export class GlassRangeSliderSpecimen extends StatefulComponent<{}, RangeSpecimenState> {
  state: RangeSpecimenState = { lower: 0.2, upper: 0.7, wideLower: 0.3, wideUpper: 0.8 };

  private onRange = (lower: number, upper: number): void => {
    this.setState({ lower, upper });
  };

  private onWideRange = (lower: number, upper: number): void => {
    this.setState({ wideLower: lower, wideUpper: upper });
  };

  onRender(): void {
    const { lower, upper, wideLower, wideUpper } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption={`minimumSpan 默认 0.12 · ${percent(lower)} – ${percent(upper)}`} height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassRangeSlider lower={lower} upper={upper} onChange={this.onRange} accessibilityLabel="目录样品：范围滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption="enabled=false" height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassRangeSlider lower={0.2} upper={0.7} enabled={false} onChange={this.onRange} accessibilityLabel="目录样品：停用的范围滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase
        caption={`minimumSpan=${WIDE_MINIMUM_SPAN} · ${percent(wideLower)} – ${percent(wideUpper)}`}
        height={CONTROL_ROW_HEIGHT}
        last={true}
      >
        <GlassRangeSlider
          lower={wideLower}
          upper={wideUpper}
          minimumSpan={WIDE_MINIMUM_SPAN}
          onChange={this.onWideRange}
          accessibilityLabel="目录样品：间距更宽的范围滑块"
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassLoupeSlider ---

const LOUPE_TICK_COUNT = 5;

export const GLASS_LOUPE_SLIDER_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT);

interface LoupeSpecimenState {
  plain: number;
  ticked: number;
}

/** The thin-track slider without ticks, with five, which a release near one snaps to, and out of use. */
export class GlassLoupeSliderSpecimen extends StatefulComponent<{}, LoupeSpecimenState> {
  state: LoupeSpecimenState = { plain: 0.4, ticked: 0.5 };

  private onPlain = (value: number): void => {
    this.setState({ plain: value });
  };

  private onTicked = (value: number): void => {
    this.setState({ ticked: value });
  };

  onRender(): void {
    const { plain, ticked } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption={`无刻度 · ${percent(plain)}`} height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassLoupeSlider value={plain} onChange={this.onPlain} accessibilityLabel="目录样品：放大镜滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption="enabled=false" height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassLoupeSlider value={0.4} enabled={false} onChange={this.onPlain} accessibilityLabel="目录样品：停用的放大镜滑块" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase caption={`tickCount=${LOUPE_TICK_COUNT} · ${percent(ticked)} · 松手吸附`} height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassLoupeSlider
          value={ticked}
          tickCount={LOUPE_TICK_COUNT}
          onChange={this.onTicked}
          accessibilityLabel="目录样品：带刻度的放大镜滑块"
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSegmentedControl ---

const SEGMENTS_TWO = ['网格', '列表'];
const SEGMENTS_THREE = ['日', '周', '月'];
const SEGMENTS_FIVE = ['一', '二', '三', '四', '五'];

export const GLASS_SEGMENTED_CONTROL_SPECIMEN_HEIGHT = rowsHeight(height.menuRow, height.menuRow, height.menuRow, height.menuRow, height.compact);

interface SegmentedSpecimenState {
  two: number;
  three: number;
  five: number;
  compact: number;
}

/** The segmented control with two, three and five segments, out of use, and at its compact height. */
export class GlassSegmentedControlSpecimen extends StatefulComponent<{}, SegmentedSpecimenState> {
  state: SegmentedSpecimenState = { two: 0, three: 1, five: 2, compact: 0 };

  private onTwo = (index: number): void => {
    this.setState({ two: index });
  };

  private onThree = (index: number): void => {
    this.setState({ three: index });
  };

  private onFive = (index: number): void => {
    this.setState({ five: index });
  };

  private onCompact = (index: number): void => {
    this.setState({ compact: index });
  };

  onRender(): void {
    const { two, three, five, compact } = this.state;
    <SpecimenRow height={height.menuRow}>
      <SpecimenCase caption="2 段" height={height.menuRow} last={true}>
        <GlassSegmentedControl labels={SEGMENTS_TWO} selectedIndex={two} onChange={this.onTwo} height={height.menuRow} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.menuRow}>
      <SpecimenCase caption="3 段" height={height.menuRow} last={true}>
        <GlassSegmentedControl labels={SEGMENTS_THREE} selectedIndex={three} onChange={this.onThree} height={height.menuRow} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.menuRow}>
      <SpecimenCase caption="5 段" height={height.menuRow} last={true}>
        <GlassSegmentedControl labels={SEGMENTS_FIVE} selectedIndex={five} onChange={this.onFive} height={height.menuRow} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.menuRow}>
      <SpecimenCase caption="enabled=false" height={height.menuRow} last={true}>
        <GlassSegmentedControl labels={SEGMENTS_THREE} selectedIndex={1} enabled={false} onChange={this.onThree} height={height.menuRow} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.compact} last={true}>
      <SpecimenCase caption={`height=${height.compact}：标签小一号`} height={height.compact} last={true}>
        <GlassSegmentedControl labels={SEGMENTS_THREE} selectedIndex={compact} onChange={this.onCompact} height={height.compact} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassTextField ---

export const GLASS_TEXT_FIELD_SPECIMEN_HEIGHT = rowsHeight(TEXT_FIELD_HEIGHT, TEXT_FIELD_HEIGHT, TEXT_FIELD_HEIGHT, TEXT_FIELD_HEIGHT);

interface TextFieldSpecimenState {
  plain: string;
  secret: string;
  clearable: string;
  /** Which of the fields is being edited, for the caption of the first. */
  focused: boolean;
}

/** The text field: plain, secure, with an accessory after the text, and not editable. */
export class GlassTextFieldSpecimen extends StatefulComponent<{}, TextFieldSpecimenState> {
  state: TextFieldSpecimenState = { plain: '', secret: 'liquid', clearable: 'Valdi Glass', focused: false };

  private readonly themeSource = new GlassThemeSource(this);

  private onPlain = (text: string): void => {
    this.setState({ plain: text });
  };

  private onPlainFocus = (focused: boolean): void => {
    this.setState({ focused });
  };

  private onSecret = (text: string): void => {
    this.setState({ secret: text });
  };

  private onClearable = (text: string): void => {
    this.setState({ clearable: text });
  };

  private onClear = (): void => {
    this.setState({ clearable: '' });
  };

  private onReadOnly = (): void => {
    // The field is not editable, so it reports no change.
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { plain, secret, clearable, focused } = this.state;
    <SpecimenRow height={TEXT_FIELD_HEIGHT}>
      <SpecimenCase caption={focused ? '默认 · 正在编辑' : '默认 · placeholder'} height={TEXT_FIELD_HEIGHT} last={true}>
        <GlassTextField
          value={plain}
          placeholder="点这里输入"
          accessibilityLabel="目录样品：文本框"
          onChange={this.onPlain}
          onFocusChange={this.onPlainFocus}
        />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TEXT_FIELD_HEIGHT}>
      <SpecimenCase caption="secure" height={TEXT_FIELD_HEIGHT} last={true}>
        <GlassTextField value={secret} secure={true} placeholder="密码" accessibilityLabel="目录样品：密文文本框" onChange={this.onSecret} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TEXT_FIELD_HEIGHT}>
      <SpecimenCase caption="子元素作附件：清除按钮" height={TEXT_FIELD_HEIGHT} last={true}>
        <GlassTextField value={clearable} placeholder="已清空" accessibilityLabel="目录样品：带清除按钮的文本框" onChange={this.onClearable}>
          <GlassPressable
            width={height.pill}
            height={height.pill}
            borderRadius={pillRadius(height.pill)}
            backgroundColor={theme.platterFill}
            {...touchArea(height.pill, height.pill)}
            justifyContent="center"
            alignItems="center"
            accessibilityLabel="清空"
            onTap={this.onClear}
          >
            <GlassIcon name="close" size={16} color={theme.primaryText} />
          </GlassPressable>
        </GlassTextField>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TEXT_FIELD_HEIGHT} last={true}>
      <SpecimenCase caption="enabled=false：只显示" height={TEXT_FIELD_HEIGHT} last={true}>
        <GlassTextField value="不可编辑的文字" enabled={false} accessibilityLabel="目录样品：不可编辑的文本框" onChange={this.onReadOnly} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassCapsuleSlider ---

/** Height of the capsules shown: the kit's own. */
const CAPSULE_HEIGHT = GLASS_METRICS.space(40);

export const GLASS_CAPSULE_SLIDER_SPECIMEN_HEIGHT = rowsHeight(CAPSULE_HEIGHT);

interface CapsuleSliderSpecimenState {
  plain: number;
  withIcon: number;
  commits: number;
}

/** The capsule with and without an icon, and one out of use. It stands on the wallpaper. */
export class GlassCapsuleSliderSpecimen extends StatefulComponent<{}, CapsuleSliderSpecimenState> {
  state: CapsuleSliderSpecimenState = { plain: 0.4, withIcon: 0.7, commits: 0 };

  private onPlain = (plain: number): void => {
    this.setState({ plain });
  };

  private onWithIcon = (withIcon: number): void => {
    this.setState({ withIcon });
  };

  private onCommit = (): void => {
    this.setState({ commits: this.state.commits + 1 });
  };

  private ignore = (): void => {};

  onRender(): void {
    const { plain, withIcon, commits } = this.state;
    <SpecimenRow height={CAPSULE_HEIGHT} last={true}>
      <SpecimenCase caption={`${percent(plain)}`} height={CAPSULE_HEIGHT} well={false} align="center">
        <GlassCapsuleSlider value={plain} onChange={this.onPlain} accessibilityLabel="目录样品：无图标的胶囊" />
      </SpecimenCase>
      <SpecimenCase caption={`icon · 松手 ${commits}`} height={CAPSULE_HEIGHT} well={false} align="center">
        <GlassCapsuleSlider value={withIcon} onChange={this.onWithIcon} onCommit={this.onCommit} icon="sun" accessibilityLabel="目录样品：亮度胶囊" />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={CAPSULE_HEIGHT} well={false} align="center" last={true}>
        <GlassCapsuleSlider value={0.55} enabled={false} onChange={this.ignore} icon="music" accessibilityLabel="目录样品：停用的胶囊" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassStepper ---

export const GLASS_STEPPER_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT);

interface StepperSpecimenState {
  level: number;
  share: number;
}

/** The stepper over whole numbers and over tenths, at an end of its range, and out of use. */
export class GlassStepperSpecimen extends StatefulComponent<{}, StepperSpecimenState> {
  state: StepperSpecimenState = { level: 2, share: 0.8 };

  private onLevel = (level: number): void => {
    this.setState({ level });
  };

  private onShare = (share: number): void => {
    this.setState({ share });
  };

  private ignore = (): void => {};

  onRender(): void {
    const { level, share } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption={`0…3 · ${level}`} height={CONTROL_ROW_HEIGHT} align="flex-start">
        <GlassStepper value={level} onChange={this.onLevel} max={3} decrementLabel="目录样品：减一" incrementLabel="目录样品：加一" />
      </SpecimenCase>
      <SpecimenCase caption={`step=0.1 · ${share}`} height={CONTROL_ROW_HEIGHT} align="flex-start" last={true}>
        <GlassStepper value={share} onChange={this.onShare} max={1} step={0.1} decrementLabel="目录样品：减一成" incrementLabel="目录样品：加一成" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase caption="到头：一半停用" height={CONTROL_ROW_HEIGHT} align="flex-start">
        <GlassStepper value={0} onChange={this.ignore} max={3} decrementLabel="目录样品：已到最小" incrementLabel="目录样品：到头的步进加一" />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={CONTROL_ROW_HEIGHT} align="flex-start" last={true}>
        <GlassStepper value={2} enabled={false} onChange={this.ignore} max={3} decrementLabel="目录样品：停用的减" incrementLabel="目录样品：停用的加" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassChip ---

const CHIP_HEIGHT = height.menuRow;
const CHIPS = ['HDR', '色散', '120Hz'];

export const GLASS_CHIP_SPECIMEN_HEIGHT = rowsHeight(CHIP_HEIGHT, CHIP_HEIGHT);

interface ChipSpecimenState {
  /** One bit per chip, set while the chip is chosen. */
  chosen: number;
}

/** Chips that are chosen one by one, as wide as their labels and sharing a row, and two out of use. They stand on the wallpaper. */
export class GlassChipSpecimen extends StatefulComponent<{}, ChipSpecimenState> {
  state: ChipSpecimenState = { chosen: 1 };

  private readonly handlers = CHIPS.map((_, index) => (selected: boolean): void => {
    const bit = 1 << index;
    this.setState({ chosen: selected ? this.state.chosen | bit : this.state.chosen & ~bit });
  });

  private ignore = (): void => {};

  onRender(): void {
    const { chosen } = this.state;
    <SpecimenRow height={CHIP_HEIGHT}>
      <SpecimenCase caption="多选 · 平分一行" height={CHIP_HEIGHT} well={false} last={true}>
        <layout flexDirection="row" width="100%">
          {CHIPS.forEach((chip, index) => {
            <GlassChip
              key={chip}
              label={chip}
              selected={((chosen >> index) & 1) === 1}
              onChange={this.handlers[index]}
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              marginRight={index < CHIPS.length - 1 ? GLASS_METRICS.spacing.gap : 0}
            />;
          })}
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CHIP_HEIGHT} last={true}>
      <SpecimenCase caption="按标签宽" height={CHIP_HEIGHT} well={false} align="flex-start">
        <GlassChip label="水滴桥" selected={false} onChange={this.ignore} />
      </SpecimenCase>
      <SpecimenCase caption="停用·未选" height={CHIP_HEIGHT} well={false} align="flex-start">
        <GlassChip label="水滴桥" selected={false} enabled={false} onChange={this.ignore} />
      </SpecimenCase>
      <SpecimenCase caption="停用·已选" height={CHIP_HEIGHT} well={false} align="flex-start" last={true}>
        <GlassChip label="水滴桥" selected={true} enabled={false} onChange={this.ignore} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSelect ---

const REFRESH_RATES: GlassSelectOption[] = [
  { id: 'auto', title: '自适应', icon: 'bolt' },
  { id: '120', title: '120 Hz', icon: 'refresh' },
  { id: '60', title: '60 Hz', icon: 'refresh' },
  { id: '240', title: '240 Hz（此屏不支持）', icon: 'refresh', enabled: false },
  { id: '30', title: '30 Hz', icon: 'refresh' },
];
/** More than the list shows at once, so it scrolls. */
const CITIES: GlassSelectOption[] = [
  'Amsterdam', 'Athens', 'Bangkok', 'Beijing', 'Berlin', 'Cairo', 'Chicago', 'Dubai', 'Helsinki', 'Istanbul', 'Lima', 'London',
  'Madrid', 'Oslo', 'Paris', 'Seoul', 'Shanghai', 'Sydney', 'Tokyo', 'Toronto',
].map(city => ({ id: city, title: city }));

const NO_OPTIONS: GlassSelectOption[] = [];

export const GLASS_SELECT_SPECIMEN_HEIGHT = rowsHeight(CONTROL_ROW_HEIGHT, CONTROL_ROW_HEIGHT);

interface SelectSpecimenState {
  rate: string;
  city?: string;
}

/** The select over a few options, one of them out of use, over enough to scroll, and out of use itself. */
export class GlassSelectSpecimen extends StatefulComponent<{}, SelectSpecimenState> {
  state: SelectSpecimenState = { rate: '120' };

  private onRate = (rate: string): void => {
    this.setState({ rate });
  };

  private onCity = (city: string): void => {
    this.setState({ city });
  };

  private ignore = (): void => {};

  onRender(): void {
    const { rate, city } = this.state;
    <SpecimenRow height={CONTROL_ROW_HEIGHT}>
      <SpecimenCase caption="一项停用" height={CONTROL_ROW_HEIGHT}>
        <GlassSelect options={REFRESH_RATES} value={rate} onChange={this.onRate} accessibilityLabel="目录样品：刷新率" />
      </SpecimenCase>
      <SpecimenCase caption="长列表 · 未选" height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassSelect options={CITIES} value={city} onChange={this.onCity} placeholder="选个城市" accessibilityLabel="目录样品：城市" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CONTROL_ROW_HEIGHT} last={true}>
      <SpecimenCase caption="enabled=false" height={CONTROL_ROW_HEIGHT}>
        <GlassSelect options={REFRESH_RATES} value="auto" enabled={false} onChange={this.ignore} accessibilityLabel="目录样品：停用的选择框" />
      </SpecimenCase>
      <SpecimenCase caption="没有选项" height={CONTROL_ROW_HEIGHT} last={true}>
        <GlassSelect options={NO_OPTIONS} onChange={this.ignore} placeholder="点了不打开" accessibilityLabel="目录样品：没有选项的选择框" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassMenuButton ---

const MENU_BUTTON_SIZE = height.control;

export const GLASS_MENU_BUTTON_SPECIMEN_HEIGHT = rowsHeight(MENU_BUTTON_SIZE);

const ignoreTap = (): void => {};
const SHORT_MENU: GlassMenuItem[] = [
  { icon: 'star', title: '收藏', onTap: ignoreTap },
  { icon: 'layers', title: '停用的一项', enabled: false, onTap: ignoreTap },
  { icon: 'close', title: '收起菜单', role: 'destructive', onTap: ignoreTap },
];
/** More than a phone is high, so the menu scrolls. */
const LONG_MENU: GlassMenuItem[] = Array.from({ length: 24 }, (_, index) => ({ title: `第 ${index + 1} 项`, onTap: ignoreTap }));

export class GlassMenuButtonSpecimen extends Component<{}> {
  onRender(): void {
    <SpecimenRow height={MENU_BUTTON_SIZE} last={true}>
      <SpecimenCase caption="三项" height={MENU_BUTTON_SIZE}>
        <GlassMenuButton icon="plus" accessibilityLabel="目录样品：打开菜单" items={SHORT_MENU} />
      </SpecimenCase>
      <SpecimenCase caption="长列表" height={MENU_BUTTON_SIZE}>
        <GlassMenuButton icon="layers" accessibilityLabel="目录样品：打开长菜单" items={LONG_MENU} />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={MENU_BUTTON_SIZE} last={true}>
        <GlassMenuButton icon="plus" accessibilityLabel="目录样品：停用的菜单按钮" items={SHORT_MENU} enabled={false} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassCalendar ---

const WEEKDAYS = ['日', '一', '二', '三', '四', '五', '六'];
const CALENDAR_TODAY: GlassDate = { year: 2026, month: 12, day: 24 };
const CALENDAR_MIN: GlassDate = { year: 2026, month: 11, day: 9 };
const CALENDAR_MAX: GlassDate = { year: 2027, month: 2, day: 19 };
/** Wide enough for its days, and no wider than a panel that holds one. */
const CALENDAR_MAX_WIDTH = 320;
const CALENDAR_HEIGHT = calendarHeight(6, true);

export const GLASS_CALENDAR_SPECIMEN_HEIGHT = rowsHeight(CALENDAR_HEIGHT);

interface CalendarSpecimenState {
  date: GlassDate;
}

/** The calendar with a header: weeks from Monday, weekends out of use, today marked, and an end to both sides. */
export class GlassCalendarSpecimen extends StatefulComponent<{}, CalendarSpecimenState> {
  state: CalendarSpecimenState = { date: { year: 2026, month: 12, day: 31 } };

  private onDate = (date: GlassDate): void => {
    this.setState({ date });
  };

  private isWeekend = (date: GlassDate): boolean => weekdayOf(date) === 0 || weekdayOf(date) === 6;
  private monthTitle = ({ year, month }: GlassMonth): string => `${year} 年 ${month} 月`;
  private describe = ({ year, month, day }: GlassDate): string => `${year} 年 ${month} 月 ${day} 日`;

  onRender(): void {
    const { date } = this.state;
    <SpecimenRow height={CALENDAR_HEIGHT} last={true}>
      <SpecimenCase caption={`周一起 · 周末停用 · ${this.describe(date)}`} height={CALENDAR_HEIGHT} align="flex-start" last={true}>
        <layout width="100%" maxWidth={CALENDAR_MAX_WIDTH}>
          <GlassCalendar
            value={date}
            onChange={this.onDate}
            today={CALENDAR_TODAY}
            min={CALENDAR_MIN}
            max={CALENDAR_MAX}
            isDisabled={this.isWeekend}
            weekStart={1}
            weekdayLabels={WEEKDAYS}
            monthTitle={this.monthTitle}
            previousMonthLabel="目录样品：上个月"
            nextMonthLabel="目录样品：下个月"
            accessibilityLabel="目录样品：日期"
            describeDate={this.describe}
          />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassTextArea ---

/** Height of a text area with room for `lines` lines: a text field's, and a line more for each after the first. */
function textAreaHeight(lines: number): number {
  return TEXT_FIELD_HEIGHT + (lines - 1) * GLASS_METRICS.type.input.height;
}

/** The most lines each area of the specimen has, for which its row keeps room. */
const NOTE_LINES = 4;
const DRAFT_LINES = 3;
const REPLY_LINES = 3;

export const GLASS_TEXT_AREA_SPECIMEN_HEIGHT = rowsHeight(
  textAreaHeight(NOTE_LINES),
  textAreaHeight(DRAFT_LINES),
  textAreaHeight(REPLY_LINES),
  textAreaHeight(2),
);

const SAMPLE_DRAFT =
  '液态玻璃把背后的内容折射进边缘，文字仍然清晰。The text wraps by itself, 中英文混排也一样。\n第二段从新的一行开始。\n第三行刚好放满。\n再多的行就滚动。\n这是最后一行。';

interface TextAreaSpecimenState {
  note: string;
  draft: string;
  reply: string;
  /** What the return key last sent. */
  sent: string;
}

/** The text area: growing from one line, with more text than it shows, sending on return, and not editable. */
export class GlassTextAreaSpecimen extends StatefulComponent<{}, TextAreaSpecimenState> {
  state: TextAreaSpecimenState = { note: '', draft: SAMPLE_DRAFT, reply: '', sent: '' };

  private onNote = (text: string): void => {
    this.setState({ note: text });
  };

  private onDraft = (text: string): void => {
    this.setState({ draft: text });
  };

  private onReply = (text: string): void => {
    this.setState({ reply: text });
  };

  private onSend = (text: string): void => {
    this.setState({ reply: '', sent: text });
  };

  private onReadOnly = (): void => {
    // The area is not editable, so it reports no change.
  };

  onRender(): void {
    const { note, draft, reply, sent } = this.state;
    <SpecimenRow height={textAreaHeight(NOTE_LINES)}>
      <SpecimenCase caption={`minLines=1 maxLines=${NOTE_LINES}：随文字长高`} height={textAreaHeight(NOTE_LINES)} last={true}>
        <GlassTextArea
          value={note}
          minLines={1}
          maxLines={NOTE_LINES}
          placeholder="点这里输入，回车换行"
          accessibilityLabel="目录样品：多行文本框"
          onChange={this.onNote}
        />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={textAreaHeight(DRAFT_LINES)}>
      <SpecimenCase caption={`maxLines=${DRAFT_LINES}：多出的行滚动`} height={textAreaHeight(DRAFT_LINES)} last={true}>
        <GlassTextArea value={draft} maxLines={DRAFT_LINES} accessibilityLabel="目录样品：长文本框" onChange={this.onDraft} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={textAreaHeight(REPLY_LINES)}>
      <SpecimenCase
        caption={sent === '' ? 'closesOnReturn：回车发送' : `closesOnReturn · 已发送：${sent}`}
        height={textAreaHeight(REPLY_LINES)}
        last={true}
      >
        <GlassTextArea
          value={reply}
          minLines={1}
          maxLines={REPLY_LINES}
          closesOnReturn={true}
          placeholder="回复"
          accessibilityLabel="目录样品：回车发送的文本框"
          onChange={this.onReply}
          onReturn={this.onSend}
        />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={textAreaHeight(2)} last={true}>
      <SpecimenCase caption="enabled=false：只显示" height={textAreaHeight(2)} last={true}>
        <GlassTextArea
          value={'不可编辑的文字\n有两行'}
          enabled={false}
          minLines={2}
          accessibilityLabel="目录样品：不可编辑的多行文本框"
          onChange={this.onReadOnly}
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassWheelPicker ---

/** Three rows of the wheel. */
const WHEEL_HEIGHT = GLASS_METRICS.space(24);

export const GLASS_WHEEL_PICKER_SPECIMEN_HEIGHT = rowsHeight(WHEEL_HEIGHT);

const WHEEL_OPTIONS = ['24 帧', '30 帧', '60 帧', '90 帧', '120 帧'];

interface WheelPickerSpecimenState {
  index: number;
}

/** The wheel in use, and one taken out of use. */
export class GlassWheelPickerSpecimen extends StatefulComponent<{}, WheelPickerSpecimenState> {
  state: WheelPickerSpecimenState = { index: 2 };

  private onChange = (index: number): void => {
    this.setState({ index });
  };

  private ignore = (): void => {};

  onRender(): void {
    const { index } = this.state;
    <SpecimenRow height={WHEEL_HEIGHT} last={true}>
      <SpecimenCase caption={WHEEL_OPTIONS[index]} height={WHEEL_HEIGHT}>
        <GlassWheelPicker options={WHEEL_OPTIONS} selectedIndex={index} onChange={this.onChange} accessibilityLabel="目录样品：滚轮" />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={WHEEL_HEIGHT} last={true}>
        <GlassWheelPicker options={WHEEL_OPTIONS} selectedIndex={1} enabled={false} onChange={this.ignore} accessibilityLabel="目录样品：停用的滚轮" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}
