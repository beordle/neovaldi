import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { FAINT_GRAIN_MATERIAL_FLAGS } from '../theme/GalleryOptics';
import { calculatorAfter, CalculatorValue, groupedDisplay } from './Calculator';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { height, radius, spacing } = GLASS_METRICS;

const CALC_ROWS: string[][] = [
  ['7', '8', '9', '÷'],
  ['4', '5', '6', '×'],
  ['1', '2', '3', '−'],
  ['C', '0', '=', '+'],
];

/** What a screen reader calls the keys whose sign is not read as what they do. */
const KEY_NAMES: { [key: string]: string | undefined } = { C: '清除', '=': '等于', '+': '加', '−': '减', '×': '乘', '÷': '除以' };

const DISPLAY_HEIGHT = 36;
const CARD_HEIGHT =
  spacing.cardPadding * 2 + DISPLAY_HEIGHT + CALC_ROWS.length * (height.compact + spacing.gap);

interface CalculatorState {
  calc: CalculatorValue;
}

/**
 * Compact calculator card, computing from left to right: digit keys are recesses in the card, operator keys carry the accent.
 * The keys are platters, which show the finger on them.
 */
export class CalculatorExhibit extends Exhibit<ExhibitViewModel, CalculatorState> {
  state: CalculatorState = { calc: { display: '2048', fresh: true } };

  // One handler per key, created once so the keys see the same function on every render.
  private readonly keyHandlers: { [key: string]: () => void } = {};

  protected memoryKey(): string {
    return 'calculator';
  }

  onCreate(): void {
    super.onCreate();
    CALC_ROWS.forEach(row => {
      row.forEach(key => {
        this.keyHandlers[key] = () => this.setState({ calc: calculatorAfter(this.state.calc, key) });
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
      height={CARD_HEIGHT}
      marginBottom={spacing.cardGap}
      borderRadius={radius.card}
      glassBlurRadius={blurOn ? 1.55 : 0.75}
      glassTint={surfaceTint}
      refractStrength={16}
      materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
      flexDirection="column"
      padding={spacing.cardPadding}
    >
      <label value={groupedDisplay(s.calc.display)} font={systemFont(30)} textAlign="right" color={primaryText} height={DISPLAY_HEIGHT} marginBottom={spacing.gap} />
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
              accessibilityLabel={KEY_NAMES[key]}
              onTap={this.keyHandlers[key]}
            >
              <label value={key} font={systemBoldFont(18)} textAlign="center" color={isOperator ? onAccent : primaryText} width={40} height={22} />
            </GlassPlatter>;
          })}
        </view>;
      })}
    </LiquidGlass>;
  }
}
