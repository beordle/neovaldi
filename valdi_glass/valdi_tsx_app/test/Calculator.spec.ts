import 'jasmine/src/jasmine';
import { CALCULATOR_ERROR, calculatorAfter, CLEARED, groupedDisplay } from '../src/exhibits/Calculator';

function press(keys: string): string {
  return keys.split('').reduce(calculatorAfter, CLEARED).display;
}

describe('the calculator exhibit', () => {
  it('computes from left to right', () => {
    expect(press('12+30=')).toBe('42');
    expect(press('2+3×4=')).toBe('20');
    expect(press('5−8=')).toBe('-3');
  });

  it('replaces an operator pressed right after another', () => {
    expect(press('9+−4=')).toBe('5');
  });

  it('starts a new number after a result, and keeps the result for an operator', () => {
    expect(press('1+1=7')).toBe('7');
    expect(press('1+1=×5=')).toBe('10');
  });

  it('shows an error for a division by zero until cleared or typed over', () => {
    expect(press('8÷0=')).toBe(CALCULATOR_ERROR);
    expect(press('8÷0=+')).toBe(CALCULATOR_ERROR);
    expect(press('8÷0=5')).toBe('5');
    expect(press('8÷0=C')).toBe('0');
  });

  it('hides the error of binary fractions, and groups thousands', () => {
    expect(press('1÷3×3=')).toBe('1');
    expect(groupedDisplay('1234567.25')).toBe('1,234,567.25');
    expect(groupedDisplay('-1234')).toBe('-1,234');
  });
});
