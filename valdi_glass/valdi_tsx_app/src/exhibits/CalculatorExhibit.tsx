import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { FAINT_GRAIN_MATERIAL_FLAGS } from '../theme/GalleryOptics';
import { Exhibit, ExhibitViewModel } from './Exhibit';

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

/** How opaque an operator key's accent fill is while a finger is on it. */
const OPERATOR_PRESSED_ALPHA = 0.72;

interface CalculatorState {
  calcDisplay: string;
  pressedKey: string; // the key under the finger, highlighted
}

interface KeyHandlers {
  onTouchStart: () => void;
  onTouchEnd: () => void;
  onTap: () => void;
}

/** Compact calculator card: digit keys are recesses in the card, operator keys carry the accent. */
export class CalculatorExhibit extends Exhibit<ExhibitViewModel, CalculatorState> {
  state: CalculatorState = { calcDisplay: CALC_INITIAL_DISPLAY, pressedKey: '' };

  // One set of handlers per key, created once so the keys see the same functions on every render.
  private readonly keyHandlers: { [key: string]: KeyHandlers } = {};

  protected memoryKey(): string {
    return 'calculator';
  }

  protected restingState(): Partial<CalculatorState> {
    return { pressedKey: '' };
  }

  onCreate(): void {
    super.onCreate();
    CALC_ROWS.forEach(row => {
      row.forEach(key => {
        this.keyHandlers[key] = {
          onTouchStart: () => this.setState({ pressedKey: key }),
          onTouchEnd: () => this.setState({ pressedKey: '' }),
          onTap: () => this.setState({ calcDisplay: nextCalcDisplay(this.state.calcDisplay, key), pressedKey: '' }),
        };
      });
    });
  }

  onRender(): void {
    const s = this.state;
    const { primaryText, surfaceTint, platterFill, platterPressedFill, accent, onAccent } = this.themeSource.resolve();
    const { blurOn } = this.opticsSource.resolve();
    <LiquidGlass
      {...GlassMaterials.stage}
      width="100%"
      height={194}
      marginBottom={10}
      borderRadius={24}
      glassBlurRadius={blurOn ? 1.55 : 0.75}
      glassTint={surfaceTint}
      refractStrength={16}
      materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
      flexDirection="column"
      padding={12}
    >
      <label value={s.calcDisplay} font={systemFont(30)} textAlign="right" color={primaryText} height={36} marginBottom={6} />
      {CALC_ROWS.forEach(row => {
        <view flexDirection="row" height={36} marginBottom={6}>
          {row.forEach((key, ci) => {
            const handlers = this.keyHandlers[key];
            const isOperator = ci === 3;
            const pressed = s.pressedKey === key;
            <GlassPressable
              flexGrow={1}
              flexShrink={1}
              flexBasis={0}
              height={36}
              marginRight={ci < 3 ? 8 : 0}
              borderRadius={18}
              backgroundColor={
                isOperator
                  ? (pressed ? withAlpha(accent, OPERATOR_PRESSED_ALPHA) : accent)
                  : (pressed ? platterPressedFill : platterFill)
              }
              justifyContent="center"
              alignItems="center"
              onTouchStart={handlers.onTouchStart}
              onTouchEnd={handlers.onTouchEnd}
              onTap={handlers.onTap}
            >
              <label value={key === 'x' ? '×' : (key === '-' ? '−' : key)} font={systemBoldFont(18)} textAlign="center" color={isOperator ? onAccent : primaryText} width={40} height={22} />
            </GlassPressable>;
          })}
        </view>;
      })}
    </LiquidGlass>;
  }
}
