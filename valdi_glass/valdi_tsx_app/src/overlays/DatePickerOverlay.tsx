import { GlassCalendar, calendarHeight } from 'glass_kit/src/GlassCalendar';
import { GlassDate } from 'glass_kit/src/GlassDate';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

const WEEKDAY_LABELS: string[] = ['日', '一', '二', '三', '四', '五', '六'];
/** The exhibit is of one month, which is drawn in five weeks. */
const FIRST_DAY: GlassDate = { year: 2026, month: 12, day: 1 };
const LAST_DAY: GlassDate = { year: 2026, month: 12, day: 31 };
const PANEL_HEIGHT = spacing.panelPadding * 2 + height.pill + spacing.cardGap + calendarHeight(5);

function describeDate({ year, month, day }: GlassDate): string {
  return `${year} 年 ${month} 月 ${day} 日`;
}

/**
 * Month calendar. The day it selects is the date selection's, which its trigger card shows; the
 * selected day is filled with the accent.
 */
export class DatePickerOverlay extends PresentedOverlay<OverlayViewModel> {
  private readonly dateSource = new DateSelectionSource(this);

  private onSelectDate = (date: GlassDate): void => {
    this.dateSource.store?.set(date);
  };

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    const { panelTint, primaryText, modalScrim } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const selected = this.dateSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={modalScrim}>
      <LiquidGlass
        {...GlassMaterials.modal}
        width={316}
        maxWidth="100%"
        height={PANEL_HEIGHT}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={height.pill} marginBottom={spacing.cardGap}>
          <label
            {...type.headline}
            value={`${selected.year} 年 ${selected.month} 月 · ${selected.day} 日`}
            color={primaryText}
            width={200}
          />
          <GlassPillButton label="完成" role="accent" onTap={onDismiss} />
        </view>
        <GlassCalendar
          value={selected}
          onChange={this.onSelectDate}
          min={FIRST_DAY}
          max={LAST_DAY}
          weekdayLabels={WEEKDAY_LABELS}
          accessibilityLabel="日期"
          describeDate={describeDate}
        />
      </LiquidGlass>
    </GlassOverlay>;
  }
}
