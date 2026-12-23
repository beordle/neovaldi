import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Diameter of a day's cell. */
const DAY_SIZE = 38;

const WEEKDAY_LABELS: string[] = ['日', '一', '二', '三', '四', '五', '六'];
// Dec 2026 calendar rows (Sun..Sat; Dec 1 = Tue). 0 marks a cell outside the month.
const CAL_WEEKS: number[][] = [
  [0, 0, 1, 2, 3, 4, 5],
  [6, 7, 8, 9, 10, 11, 12],
  [13, 14, 15, 16, 17, 18, 19],
  [20, 21, 22, 23, 24, 25, 26],
  [27, 28, 29, 30, 31, 0, 0],
];

/**
 * Month calendar. The day it selects is the date selection's, which its trigger card shows; the
 * selected day is filled with the accent.
 */
export class DatePickerOverlay extends PresentedOverlay<OverlayViewModel> {
  private readonly dateSource = new DateSelectionSource(this);

  // One handler per day of the month, by day number.
  private readonly dayHandlers: Array<() => void> = [];

  onCreate(): void {
    for (let day = 1; day <= 31; day++) {
      this.dayHandlers[day] = () => this.dateSource.store?.set(day);
    }
  }

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    const { panelTint, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const selectedDay = this.dateSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={MODAL_SCRIM}>
      <LiquidGlass
        {...GlassMaterials.modal}
        width={316}
        maxWidth="100%"
        height={326}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.panelPadding}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={height.pill} marginBottom={spacing.cardGap}>
          <label {...type.headline} value={`2026 年 12 月 · ${selectedDay} 日`} color={primaryText} width={200} />
          <GlassPillButton label="完成" prominent={true} onTap={onDismiss} />
        </view>
        <view flexDirection="row" justifyContent="space-between" height={22} marginBottom={spacing.gap}>
          {WEEKDAY_LABELS.forEach(wd => {
            <label {...type.captionStrong} value={wd} textAlign="center" color={secondaryText} width={DAY_SIZE} />;
          })}
        </view>
        {CAL_WEEKS.forEach((wk, wi) => {
          <view flexDirection="row" justifyContent="space-between" height={40} marginBottom={wi < CAL_WEEKS.length - 1 ? spacing.rowGap : 0}>
            {wk.forEach(d => {
              if (d === 0) {
                // A cell outside the month only keeps the days in their columns.
                <view width={DAY_SIZE} height={DAY_SIZE} />;
                return;
              }
              const isSel = d === selectedDay;
              <GlassPressable
                width={DAY_SIZE}
                height={DAY_SIZE}
                borderRadius={pillRadius(DAY_SIZE)}
                {...touchArea(DAY_SIZE, DAY_SIZE)}
                backgroundColor={isSel ? accent : 'rgba(0,0,0,0)'}
                justifyContent="center"
                alignItems="center"
                onTap={this.dayHandlers[d]}
              >
                <label
                  {...(isSel ? type.bodyStrong : type.body)}
                  value={`${d}`}
                  textAlign="center"
                  color={isSel ? onAccent : primaryText}
                  width={34}
                />
              </GlassPressable>;
            })}
          </view>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
