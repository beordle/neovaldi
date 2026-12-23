import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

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
 * selected day is filled with the selected swatch.
 */
export class DatePickerOverlay extends PresentedOverlay<OverlayViewModel> {
  private readonly dateSource = new DateSelectionSource(this);
  private readonly swatchSource = new SwatchSource(this);

  // One handler per day of the month, by day number.
  private readonly dayHandlers: Array<() => void> = [];

  onCreate(): void {
    for (let day = 1; day <= 31; day++) {
      this.dayHandlers[day] = () => this.dateSource.store?.set(day);
    }
  }

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    const { isLight, primaryText, secondaryText, accent, onAccent } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const selectedDay = this.dateSource.resolve();
    const swatch = SWATCH_COLORS[this.swatchSource.resolve()];
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor="rgba(0,0,0,0.36)">
      <LiquidGlass
        {...GlassMaterials.modal}
        width={316}
        maxWidth="100%"
        height={324}
        borderRadius={30}
        glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={18}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={28} marginBottom={12}>
          <label value={`2026 年 12 月 · ${selectedDay} 日`} font={systemBoldFont(16)} color={primaryText} width={200} height={22} />
          <GlassPressable
            width={54}
            height={28}
            borderRadius={14}
            backgroundColor={accent}
            justifyContent="center"
            alignItems="center"
            onTap={onDismiss}
          >
            <label value="完成" font={systemBoldFont(12)} textAlign="center" color={onAccent} width={42} height={16} />
          </GlassPressable>
        </view>
        <view flexDirection="row" justifyContent="space-between" height={22} marginBottom={8}>
          {WEEKDAY_LABELS.forEach(wd => {
            <label value={wd} font={systemBoldFont(11)} textAlign="center" color={secondaryText} width={38} height={18} />;
          })}
        </view>
        {CAL_WEEKS.forEach(wk => {
          <view flexDirection="row" justifyContent="space-between" height={40} marginBottom={4}>
            {wk.forEach(d => {
              if (d === 0) {
                // A cell outside the month only keeps the days in their columns.
                <view width={38} height={38} />;
                return;
              }
              const isSel = d === selectedDay;
              <GlassPressable
                width={38}
                height={38}
                borderRadius={19}
                backgroundColor={isSel ? swatch.hex : 'rgba(0,0,0,0)'}
                justifyContent="center"
                alignItems="center"
                onTap={this.dayHandlers[d]}
              >
                <label
                  value={`${d}`}
                  font={isSel ? systemBoldFont(14) : systemFont(13)}
                  textAlign="center"
                  color={isSel ? '#FFFFFF' : primaryText}
                  width={34}
                  height={18}
                />
              </GlassPressable>;
            })}
          </view>;
        })}
      </LiquidGlass>
    </GlassOverlay>;
  }
}
