import { GlassBarChart } from 'glass_kit/src/GlassBarChart';
import { GlassChartSeries, GlassChartSlice } from 'glass_kit/src/GlassChart';
import { GlassDonutChart, donutChartHeight } from 'glass_kit/src/GlassDonutChart';
import { GlassLineChart } from 'glass_kit/src/GlassLineChart';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSparkline } from 'glass_kit/src/GlassSparkline';
import { Component } from 'valdi_core/src/Component';
import { SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const CHART_HEIGHT = GLASS_METRICS.space(44);

// --- GlassLineChart ---

const HOURS = Array.from({ length: 12 }, (_, index) => `${index * 2}时`);
const TEMPERATURES: GlassChartSeries[] = [
  { name: '室内', values: [21.4, 21.1, 20.9, 20.8, 21.6, 22.5, 23.1, 23.6, 23.4, 22.8, 22.2, 21.7] },
  // Two hours the probe was away.
  { name: '室外', values: [14.2, 13.1, 12.6, 13.4, 16.8, 20.3, undefined, undefined, 21.9, 18.6, 16.4, 15.1] },
];
const STEPS: GlassChartSeries[] = [{ name: '步数', values: [0, 0, 0, 420, 2860, 1240, 3120, 980, 1460, 4380, 1710, 260] }];
const degrees = (value: number): string => `${value}°`;

export const GLASS_LINE_CHART_SPECIMEN_HEIGHT = rowsHeight(CHART_HEIGHT, CHART_HEIGHT);

/** Two lines, one with a gap, and one line over the area it stands on. */
export class GlassLineChartSpecimen extends Component {
  onRender(): void {
    <SpecimenRow height={CHART_HEIGHT}>
      <SpecimenCase caption="两组 · 缺两个值 · formatValue" height={CHART_HEIGHT} last={true}>
        <GlassLineChart labels={HOURS} series={TEMPERATURES} formatValue={degrees} height={CHART_HEIGHT} accessibilityLabel="目录样品：一天的气温" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CHART_HEIGHT} last={true}>
      <SpecimenCase caption="area=true" height={CHART_HEIGHT} last={true}>
        <GlassLineChart labels={HOURS} series={STEPS} area={true} height={CHART_HEIGHT} accessibilityLabel="目录样品：一天的步数" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassBarChart ---

const MONTHS = ['1月', '2月', '3月', '4月', '5月', '6月'];
const GROUPED: GlassChartSeries[] = [
  { name: '今年', values: [320, 280, 410, 390, 460, 520] },
  { name: '去年', values: [260, 300, 330, 350, 380, 410] },
];
const STACKED: GlassChartSeries[] = [
  { name: '订阅', values: [180, 190, 220, 240, 260, 300] },
  { name: '单买', values: [90, 60, 120, 80, 130, 150] },
  { name: '退款', values: [-30, -22, -41, -18, -36, -28] },
];

export const GLASS_BAR_CHART_SPECIMEN_HEIGHT = rowsHeight(CHART_HEIGHT, CHART_HEIGHT);

/** Two series beside each other, and three on each other, of which one is negative. */
export class GlassBarChartSpecimen extends Component {
  onRender(): void {
    <SpecimenRow height={CHART_HEIGHT}>
      <SpecimenCase caption="并排" height={CHART_HEIGHT} last={true}>
        <GlassBarChart labels={MONTHS} series={GROUPED} height={CHART_HEIGHT} accessibilityLabel="目录样品：每月销量" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={CHART_HEIGHT} last={true}>
      <SpecimenCase caption="stacked=true · 负值在零线下" height={CHART_HEIGHT} last={true}>
        <GlassBarChart labels={MONTHS} series={STACKED} stacked={true} height={CHART_HEIGHT} accessibilityLabel="目录样品：每月收入" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassDonutChart ---

const STORAGE: GlassChartSlice[] = [
  { name: '照片', value: 84 },
  { name: '应用', value: 52 },
  { name: '系统', value: 24 },
  { name: '音乐', value: 18 },
  { name: '文稿', value: 9 },
  { name: '邮件', value: 5 },
  { name: '信息', value: 4 },
  { name: '缓存', value: 3 },
];
const gigabytes = (value: number): string => `${value} GB`;
const DONUT_HEIGHT = donutChartHeight(6);

export const GLASS_DONUT_CHART_SPECIMEN_HEIGHT = rowsHeight(DONUT_HEIGHT);

/** Eight parts, of which the last three are gathered into one. */
export class GlassDonutChartSpecimen extends Component {
  onRender(): void {
    <SpecimenRow height={DONUT_HEIGHT} last={true}>
      <SpecimenCase caption="8 项 · restLabel 合并第六项起" height={DONUT_HEIGHT} last={true}>
        <GlassDonutChart slices={STORAGE} totalLabel="已用" restLabel="其他" size={GLASS_METRICS.space(32)} formatValue={gigabytes} accessibilityLabel="目录样品：储存空间" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSparkline ---

const UP = [12, 14, 13, 17, 16, 21, 20, 26, 25, 31];
const DOWN = [31, 28, 29, 24, undefined, 22, 23, 17, 18, 12];
const SPARKLINE_HEIGHT = GLASS_METRICS.height.control;

export const GLASS_SPARKLINE_SPECIMEN_HEIGHT = rowsHeight(SPARKLINE_HEIGHT);

/** A line, one with a gap, and one over its area. */
export class GlassSparklineSpecimen extends Component {
  onRender(): void {
    <SpecimenRow height={SPARKLINE_HEIGHT} last={true}>
      <SpecimenCase caption="默认" height={SPARKLINE_HEIGHT}>
        <GlassSparkline values={UP} />
      </SpecimenCase>
      <SpecimenCase caption="缺一个值" height={SPARKLINE_HEIGHT}>
        <GlassSparkline values={DOWN} />
      </SpecimenCase>
      <SpecimenCase caption="area=true" height={SPARKLINE_HEIGHT} last={true}>
        <GlassSparkline values={UP} area={true} height={SPARKLINE_HEIGHT} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}
