export type CalculatorOperator = '+' | '−' | '×' | '÷';

/** A calculator between two keys. */
export interface CalculatorValue {
  /** The number on display, as typed or as computed. */
  display: string;
  /** What the next number is combined with, and how. */
  pending?: { left: number; operator: CalculatorOperator };
  /** Whether the next digit starts a new number rather than going on with the one on display. */
  fresh: boolean;
}

const MAX_DIGITS = 9;
export const CALCULATOR_ERROR = '错误';
export const CLEARED: CalculatorValue = { display: '0', fresh: true };

function combine(left: number, operator: CalculatorOperator, right: number): number {
  switch (operator) {
    case '+':
      return left + right;
    case '−':
      return left - right;
    case '×':
      return left * right;
    case '÷':
      return left / right;
  }
}

/** `value` in as many digits as the display holds, or the error it shows for what has no value. */
function shown(value: number): string {
  if (!isFinite(value)) {
    return CALCULATOR_ERROR;
  }
  return String(Number(value.toPrecision(MAX_DIGITS)));
}

/** The calculator after `key`: a digit, an operator, `=`, or `C`, which clears it. */
export function calculatorAfter(value: CalculatorValue, key: string): CalculatorValue {
  if (key === 'C') {
    return CLEARED;
  }
  if (/^\d$/.test(key)) {
    if (value.fresh || value.display === '0') {
      return { ...value, display: key, fresh: false };
    }
    return value.display.length >= MAX_DIGITS ? value : { ...value, display: value.display + key };
  }
  if (value.display === CALCULATOR_ERROR) {
    return value;
  }
  const { pending } = value;
  // An operator right after another replaces it; there is no second number to combine yet.
  const waiting = pending !== undefined && value.fresh;
  // Kept as computed, not as shown: a third times three is one.
  const result =
    pending === undefined ? Number(value.display) : waiting ? pending.left : combine(pending.left, pending.operator, Number(value.display));
  const display = pending === undefined || waiting ? value.display : shown(result);
  if (key === '=' || display === CALCULATOR_ERROR) {
    return { display, fresh: true };
  }
  return { display, fresh: true, pending: { left: result, operator: key as CalculatorOperator } };
}

/** The display with its thousands apart. */
export function groupedDisplay(display: string): string {
  if (!/^-?\d+(\.\d+)?$/.test(display)) {
    return display;
  }
  const [whole, fraction] = display.split('.');
  const grouped = whole.replace(/\B(?=(\d{3})+$)/g, ',');
  return fraction === undefined ? grouped : `${grouped}.${fraction}`;
}
