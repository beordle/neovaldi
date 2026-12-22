// Real Snapchat/Valdi apps/calculator (Calculator.ts + CalculatorApp.tsx)
// running directly on Valdi-Glass (Apple 26 Liquid Glass WebGPU Engine)!

import { StatefulComponent, Device, createReusableCallback } from './valdi_tsx_runtime.mjs';

// Verbatim logic from apps/calculator/src/Calculator.ts
export class Calculator {
  constructor() {
    this.display = '0';
    this.expression = '';
    this.accumulator = undefined;
    this.operator = undefined;
    this.fresh = true;
  }

  snapshot() {
    return { display: this.display, expression: this.expression };
  }

  press(key) {
    if (key === 'clear' || key === 'Escape') {
      this.display = '0';
      this.expression = '';
      this.accumulator = undefined;
      this.operator = undefined;
      this.fresh = true;
    } else if (/^[0-9]$/.test(key)) {
      if (this.display === 'Error') this.press('clear');
      if (this.fresh || this.display === '0') this.display = key;
      else if (this.display.length < 16) this.display += key;
      this.fresh = false;
    } else if (key === '.') {
      if (this.display === 'Error') this.press('clear');
      if (this.fresh) this.display = '0.';
      else if (!this.display.includes('.')) this.display += '.';
      this.fresh = false;
    } else if (key === 'Backspace') {
      if (this.display === 'Error') return this.press('clear');
      if (!this.fresh) {
        this.display = this.display.slice(0, -1);
        if (!this.display || this.display === '-') this.display = '0';
      }
    } else if (this.display !== 'Error') {
      if (key === 'negate') {
        if (this.display !== '0') {
          this.display = this.display.startsWith('-') ? this.display.slice(1) : '-' + this.display;
        }
      } else if (key === 'percent') {
        this.display = this.format(Number(this.display) / 100);
      } else if (key === '+' || key === '-' || key === '*' || key === '/') {
        if (this.operator && !this.fresh && !this.evaluate()) return this.snapshot();
        this.accumulator = Number(this.display);
        this.operator = key;
        this.expression = `${this.display} ${key}`;
        this.fresh = true;
      } else if ((key === '=' || key === 'Enter') && this.operator && !this.fresh) {
        const expression = `${this.expression} ${this.display} =`;
        if (this.evaluate()) this.expression = expression;
      }
    }
    return this.snapshot();
  }

  evaluate() {
    const left = this.accumulator;
    const right = Number(this.display);
    if (left === undefined || !this.operator) return true;
    const value =
      this.operator === '+' ? left + right
      : this.operator === '-' ? left - right
      : this.operator === '*' ? left * right
      : left / right;
    this.display = this.format(value);
    this.operator = undefined;
    this.accumulator = undefined;
    this.fresh = true;
    if (this.display === 'Error') this.expression = '';
    return this.display !== 'Error';
  }

  format(value) {
    if (!Number.isFinite(value)) return 'Error';
    return String(Number(value.toPrecision(12)));
  }
}

const light = {
  glassTint: 'rgba(255, 255, 255, 0.72)',
  outerStroke: 0.16,
  text: '#18202e',
  secondary: '#4b5563',
  key: 'rgba(255, 255, 255, 0.78)',
  utility: 'rgba(218, 226, 240, 0.85)',
  accent: '#ff9f0a',
  border: 'rgba(140, 150, 170, 0.25)',
};

const dark = {
  glassTint: 'rgba(16, 18, 26, 0.62)',
  outerStroke: 0.0,
  text: '#f8fafc',
  secondary: 'rgba(226, 232, 240, 0.76)',
  key: 'rgba(58, 62, 76, 0.76)',
  utility: 'rgba(116, 120, 134, 0.72)',
  accent: '#ff9f0a',
  border: 'rgba(255, 255, 255, 0.18)',
};

const keys = [
  [['AC', 'clear'], ['±', 'negate'], ['%', 'percent'], ['÷', '/']],
  [['7', '7'], ['8', '8'], ['9', '9'], ['×', '*']],
  [['4', '4'], ['5', '5'], ['6', '6'], ['−', '-']],
  [['1', '1'], ['2', '2'], ['3', '3'], ['+', '+']],
  [['⌫', 'Backspace'], ['0', '0'], ['.', '.'], ['=', '=']],
];

// Direct compiled representation of apps/calculator/src/CalculatorApp.tsx
// wrapped in Valdi-Glass <glass-view> (zero DOM, 100% WebGPU Liquid Glass!)
export class CalculatorApp extends StatefulComponent {
  constructor(renderer, viewModel, context) {
    super(renderer, viewModel, context);
    this.calculator = new Calculator();
    this.state = { ...this.calculator.snapshot(), darkMode: Device.isDarkMode() };
    this.press = (key) => {
      const next = this.calculator.press(key);
      this.setState(next);
      this.context?.reportState?.(next.display, next.expression);
    };
  }

  onCreate() {
    this.appearance = Device.observeDarkMode((darkMode) => this.setState({ darkMode }));
    this.context?.connect?.(this.press);
    this.context?.reportState?.(this.state.display, this.state.expression);
  }

  onDestroy() {
    this.appearance?.cancel();
    this.context?.connect?.(undefined);
  }

  onRender() {
    const r = this.renderer;
    const colors = this.state.darkMode ? dark : light;
    const font = this.context?.fontFamily ?? 'system';

    // Centered floating Apple 26 Liquid Glass window powered by real Valdi Flexbox!
    r.el('layout', { width: '100%', height: '100%', paddingVertical: 32, paddingHorizontal: 220, justifyContent: 'center', alignItems: 'center' }, () => {
      r.el('glass-view', {
        width: 340,
        height: 536,
        padding: 20,
        borderRadius: 36,
        squircleN: 4.0,
        glassTint: colors.glassTint,
        outerStrokeAlpha: colors.outerStroke,
        hasShadow: true,
        shadowBlur: 36,
        shadowOffsetY: 16,
      }, () => {
        // Header row: traffic lights + title
        r.el('layout', { flexDirection: 'row', height: 22, marginBottom: 10, alignItems: 'center' }, () => {
          ['#FF5F57', '#FEBC2E', '#28C840'].forEach((dot) => {
            r.el('view', { width: 12, height: 12, borderRadius: 6, marginRight: 8, backgroundColor: dot });
          });
          r.el('label', { flexGrow: 1, height: 20, value: 'VALDI TSX CALCULATOR', font: `${font} 12 bold`, color: colors.secondary, textAlign: 'right' });
        });

        // Expression & Display Readout
        r.el('layout', { height: 96, marginBottom: 14, justifyContent: 'flex-end' }, () => {
          r.el('label', { height: 24, value: this.state.expression || 'Ready', font: `${font} 16`, color: colors.secondary, textAlign: 'right' });
          r.el('label', { height: 64, value: this.state.display, font: `${font} 52 light`, color: colors.text, textAlign: 'right' });
        });

        // 5x4 Flexbox Keypad (verbatim from apps/calculator/src/CalculatorApp.tsx)
        r.el('layout', { flexGrow: 1 }, () => {
          keys.forEach((row, index) => {
            r.el('layout', { flexDirection: 'row', flexGrow: 1, marginBottom: index < 4 ? 9 : 0 }, () => {
              row.forEach(([label, key], column) => {
                const operator = ['+', '-', '*', '/', '='].includes(key);
                r.el('view', {
                  flexGrow: 1,
                  flexBasis: 0,
                  marginRight: column < 3 ? 9 : 0,
                  borderRadius: 28,
                  squircleN: 2.0,
                  backgroundColor: operator ? colors.accent : index === 0 ? colors.utility : colors.key,
                  borderWidth: 0.8,
                  borderColor: colors.border,
                  justifyContent: 'center',
                  alignItems: 'center',
                  onTap: createReusableCallback(() => this.press(key)),
                }, () => {
                  r.el('label', {
                    width: '100%',
                    height: '100%',
                    value: label,
                    font: `${font} ${operator ? 25 : 21}`,
                    color: operator ? '#ffffff' : colors.text,
                    textAlign: 'center',
                  });
                });
              });
            });
          });
        });

        // Footer hint
        r.el('label', {
          height: 18,
          marginTop: 12,
          value: 'Click keys or type  ·  Real Valdi TSX + WebGPU',
          font: `${font} 11`,
          color: colors.secondary,
          textAlign: 'center',
        });
      });
    });
  }
}
