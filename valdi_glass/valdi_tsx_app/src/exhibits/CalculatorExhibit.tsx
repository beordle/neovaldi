import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { FAINT_GRAIN_MATERIAL_FLAGS } from '../theme/GalleryOptics';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { height, radius, spacing } = GLASS_METRICS;

const CALC_ROWS: string[][] = [
  ['7', '8', '9', 'x'],
  ['4', '5', '6', '-'],
  ['1', '2', '3', '+'],
];

const CALC_INITIAL_DISPLAY = '2,048';

/** The display after `key` is pressed. Operators act on the shown number straight away. */
function nextCalcDisplay(display: string, key: string): string {
  const cur = display.replace(/,/g, '');
  let next = cur;
  if (key === '+') {
    next = String((parseInt(cur, 10) || 0) + 128);
  } else if (key === '-') {
    next = String(Math.max(0, (parseInt(cur, 10) || 0) - 128));
  } else if (key === 'x') {
    next = String((parseInt(cur, 10) || 1) * 2);
  } else {
    next = cur === '2048' || cur === '0' ? key : (cur + key).slice(0, 7);
  }
  return Number(next).toLocaleString('en-US');
}

interface CalculatorState {
  calcDisplay: string;
}

/**
 * Compact calculator card: digit keys are recesses in the card, operator keys carry the accent.
 * The keys are platters, which show the finger on them.
 */
export class CalculatorExhibit extends Exhibit<ExhibitViewModel, CalculatorState> {
  state: CalculatorState = { calcDisplay: CALC_INITIAL_DISPLAY };

  // One handler per key, created once so the keys see the same function on every render.
  private readonly keyHandlers: { [key: string]: () => void } = {};

  protected memoryKey(): string {
    return 'calculator';
  }

  onCreate(): void {
    super.onCreate();
    CALC_ROWS.forEach(row => {
      row.forEach(key => {
        this.keyHandlers[key] = () => this.setState({ calcDisplay: nextCalcDisplay(this.state.calcDisplay, key) });
      });
    });
  }

  onRender(): void {
    const s = this.state;
    const { primaryText, surfaceTint, accent, onAccent } = this.themeSource.resolve();
    const { blurOn } = this.opticsSource.resolve();
    <LiquidGlass
      {...GlassMaterials.stage}
      width="100%"
      height={194}
      marginBottom={spacing.cardGap}
      borderRadius={radius.card}
      glassBlurRadius={blurOn ? 1.55 : 0.75}
      glassTint={surfaceTint}
      refractStrength={16}
      materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
      flexDirection="column"
      padding={spacing.cardPadding}
    >
      <label value={s.calcDisplay} font={systemFont(30)} textAlign="right" color={primaryText} height={36} marginBottom={spacing.gap} />
      {CALC_ROWS.forEach((row, ri) => {
        <view flexDirection="row" height={height.compact} marginBottom={ri < CALC_ROWS.length - 1 ? spacing.gap : 0}>
          {row.forEach((key, ci) => {
            const isOperator = ci === 3;
            <GlassPlatter
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              height={height.compact}
              marginRight={ci < 3 ? spacing.gap : 0}
              borderRadius={pillRadius(height.compact)}
              fillColor={isOperator ? accent : undefined}
              justifyContent="center"
              alignItems="center"
              onTap={this.keyHandlers[key]}
            >
              <label value={key === 'x' ? '×' : (key === '-' ? '−' : key)} font={systemBoldFont(18)} textAlign="center" color={isOperator ? onAccent : primaryText} width={40} height={22} />
            </GlassPlatter>;
          })}
        </view>;
      })}
    </LiquidGlass>;
  }
}
