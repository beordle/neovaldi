import { GlassFocusKeys } from 'glass_kit/src/GlassFocusKeys';
import { GlassKey, GlassKeyPress, GlassKeys } from 'glass_kit/src/GlassKeys';
import { SLIDER_KEY_STEP, movedValue, rangeAfter, sliderValueAfter, toggleAfter, valueMoveOf } from 'glass_kit/src/GlassValueKeys';
import 'jasmine/src/jasmine';

function press(key: GlassKey, more: Partial<GlassKeyPress> = {}): GlassKeyPress {
  return { key, shift: false, modified: false, ...more };
}

/** A rendered element as far as a holder sees it: its id. */
function element(id: number): { id: number; getAttributeNames(): never[] } {
  return { id, getAttributeNames: () => [] };
}

describe('what a key asks of a value', () => {
  it('is a step up for the up arrow and the arrow that points the way the layout runs, a step down for the other two', () => {
    expect(valueMoveOf(press('ArrowRight'))).toBe(1);
    expect(valueMoveOf(press('ArrowUp'))).toBe(1);
    expect(valueMoveOf(press('ArrowLeft'))).toBe(-1);
    expect(valueMoveOf(press('ArrowDown'))).toBe(-1);
  });

  it('turns left and right around in a right-to-left layout, and leaves up and down', () => {
    expect(valueMoveOf(press('ArrowLeft', { rightToLeft: true }))).toBe(1);
    expect(valueMoveOf(press('ArrowRight', { rightToLeft: true }))).toBe(-1);
    expect(valueMoveOf(press('ArrowUp', { rightToLeft: true }))).toBe(1);
    expect(valueMoveOf(press('ArrowDown', { rightToLeft: true }))).toBe(-1);
  });

  it('is an end for Home and End, whichever way the layout runs', () => {
    expect(valueMoveOf(press('Home'))).toBe('least');
    expect(valueMoveOf(press('End'))).toBe('most');
    expect(valueMoveOf(press('Home', { rightToLeft: true }))).toBe('least');
  });

  it('is nothing for a shortcut or for a key that moves no value', () => {
    expect(valueMoveOf(press('ArrowRight', { modified: true }))).toBeUndefined();
    expect(valueMoveOf(press('Enter'))).toBeUndefined();
    expect(valueMoveOf(press('Escape'))).toBeUndefined();
    expect(valueMoveOf(press('Tab'))).toBeUndefined();
  });
});

describe('a value moved by a key', () => {
  it('steps on the grid counted from its least, and stops at its ends', () => {
    expect(movedValue(3, 1, 0, 10, 1)).toBe(4);
    expect(movedValue(3, -1, 0, 10, 2)).toBe(2);
    expect(movedValue(10, 1, 0, 10, 1)).toBe(10);
    expect(movedValue(0, -1, 0, 10, 1)).toBe(0);
  });

  it('goes to the end a move names', () => {
    expect(movedValue(3, 'least', -5, 10, 1)).toBe(-5);
    expect(movedValue(3, 'most', -5, 10, 1)).toBe(10);
  });
});

describe('a slider under the keys', () => {
  it('moves a twentieth of its track when it has no step of its own', () => {
    expect(SLIDER_KEY_STEP).toBe(0.05);
    expect(sliderValueAfter(press('ArrowRight'), 0.5)).toBe(0.55);
    expect(sliderValueAfter(press('ArrowDown'), 0.5)).toBe(0.45);
  });

  it('moves by its own step when it has one', () => {
    expect(sliderValueAfter(press('ArrowRight'), 0.5, 0.25)).toBe(0.75);
    expect(sliderValueAfter(press('ArrowLeft'), 0.5, 0.25)).toBe(0.25);
  });

  it('arrives at its ends exactly, and stays there', () => {
    let value = 0.5;
    for (let i = 0; i < 10; i++) {
      value = sliderValueAfter(press('ArrowUp'), value) ?? value;
    }
    expect(value).toBe(1);
    expect(sliderValueAfter(press('ArrowUp'), 1)).toBe(1);
    expect(sliderValueAfter(press('Home'), 0.62)).toBe(0);
    expect(sliderValueAfter(press('End'), 0.62)).toBe(1);
  });

  it('lands on the grid from a value a finger left between two steps', () => {
    expect(sliderValueAfter(press('ArrowRight'), 0.62)).toBe(0.65);
    expect(sliderValueAfter(press('ArrowLeft'), 0.62)).toBe(0.55);
  });

  it('runs the other way in a right-to-left layout', () => {
    expect(sliderValueAfter(press('ArrowLeft', { rightToLeft: true }), 0.5)).toBe(0.55);
  });

  it('leaves the keys that are not its own to others', () => {
    expect(sliderValueAfter(press('Enter'), 0.5)).toBeUndefined();
    expect(sliderValueAfter(press('ArrowRight', { modified: true }), 0.5)).toBeUndefined();
  });
});

describe('a range under the keys', () => {
  it('moves the thumb that has focus and leaves the other', () => {
    expect(rangeAfter(press('ArrowRight'), 'lower', 0.2, 0.8, 0.12)).toEqual({ lower: 0.25, upper: 0.8 });
    expect(rangeAfter(press('ArrowLeft'), 'upper', 0.2, 0.8, 0.12)).toEqual({ lower: 0.2, upper: 0.75 });
  });

  it('stops a thumb the least span short of the other, on the arrows and on Home and End', () => {
    expect(rangeAfter(press('ArrowRight'), 'lower', 0.65, 0.8, 0.12)).toEqual({ lower: 0.8 - 0.12, upper: 0.8 });
    expect(rangeAfter(press('End'), 'lower', 0.2, 0.8, 0.12)).toEqual({ lower: 0.8 - 0.12, upper: 0.8 });
    expect(rangeAfter(press('Home'), 'upper', 0.2, 0.8, 0.12)).toEqual({ lower: 0.2, upper: 0.2 + 0.12 });
    expect(rangeAfter(press('Home'), 'lower', 0.2, 0.8, 0.12)).toEqual({ lower: 0, upper: 0.8 });
    expect(rangeAfter(press('End'), 'upper', 0.2, 0.8, 0.12)).toEqual({ lower: 0.2, upper: 1 });
  });

  it('leaves the keys that are not its own to others', () => {
    expect(rangeAfter(press('Space'), 'lower', 0.2, 0.8, 0.12)).toBeUndefined();
  });
});

describe('a switch under the keys', () => {
  it('is on after a step up and off after a step down, whatever it was', () => {
    expect(toggleAfter(press('ArrowRight'))).toBe(true);
    expect(toggleAfter(press('ArrowUp'))).toBe(true);
    expect(toggleAfter(press('End'))).toBe(true);
    expect(toggleAfter(press('ArrowLeft'))).toBe(false);
    expect(toggleAfter(press('ArrowDown'))).toBe(false);
    expect(toggleAfter(press('Home'))).toBe(false);
  });

  it('follows the knob in a right-to-left layout, where on is to the left', () => {
    expect(toggleAfter(press('ArrowLeft', { rightToLeft: true }))).toBe(true);
    expect(toggleAfter(press('ArrowRight', { rightToLeft: true }))).toBe(false);
  });

  it('leaves Enter and the space bar to the host, which taps the switch', () => {
    expect(toggleAfter(press('Enter'))).toBeUndefined();
    expect(toggleAfter(press('Space'))).toBeUndefined();
  });
});

describe('the keys of the control that has focus', () => {
  it('go to the control whose element has focus, and to no other', () => {
    const keys = new GlassKeys();
    const got: string[] = [];
    keys.handleFocused(focused => focused === 7, () => {
      got.push('slider');
      return true;
    });
    keys.handleFocused(focused => focused === 9, () => {
      got.push('stepper');
      return true;
    });
    expect(keys.dispatch(press('ArrowRight', { focus: 9 }))).toBe(true);
    expect(got).toEqual(['stepper']);
    expect(keys.dispatch(press('ArrowRight', { focus: 3 }))).toBe(false);
    expect(keys.dispatch(press('ArrowRight'))).toBe(false);
    expect(got).toEqual(['stepper']);
  });

  it('are asked before the stack, so a shortcut of the page does not take a focused slider\'s arrows', () => {
    const keys = new GlassKeys();
    const got: string[] = [];
    keys.handleFocused(focused => focused === 7, () => {
      got.push('slider');
      return true;
    });
    keys.handle(() => {
      got.push('page');
      return true;
    });
    keys.dispatch(press('ArrowRight', { focus: 7 }));
    keys.dispatch(press('ArrowRight', { focus: 8 }));
    expect(got).toEqual(['slider', 'page']);
  });

  it('fall through to the stack when the focused control does not act on them', () => {
    const keys = new GlassKeys();
    const got: string[] = [];
    keys.handleFocused(() => true, key => key.key === 'ArrowRight');
    keys.handle(key => {
      got.push(key.key);
      return true;
    });
    expect(keys.dispatch(press('Escape', { focus: 7 }))).toBe(true);
    expect(keys.dispatch(press('ArrowRight', { focus: 7 }))).toBe(true);
    expect(got).toEqual(['Escape']);
  });

  it('stop coming once the handler is taken out, and are not counted in the depth of the stack', () => {
    const keys = new GlassKeys();
    let got = 0;
    const stop = keys.handleFocused(() => true, () => {
      got += 1;
      return true;
    });
    expect(keys.depth).toBe(0);
    keys.dispatch(press('ArrowUp', { focus: 1 }));
    stop();
    stop();
    expect(keys.dispatch(press('ArrowUp', { focus: 1 }))).toBe(false);
    expect(got).toBe(1);
  });

  it('connect to the host with the first focused handler, as with the first of the stack', () => {
    let connected = 0;
    const keys = new GlassKeys(() => {
      connected += 1;
    });
    keys.handleFocused(() => true, () => true);
    keys.handle(() => true);
    expect(connected).toBe(1);
  });
});

describe('GlassFocusKeys', () => {
  it('handles the keys while an element it was given to has focus', () => {
    const keys = new GlassKeys();
    const got: string[] = [];
    const control = new GlassFocusKeys(key => {
      got.push(key.key);
      return true;
    }, keys);
    expect(keys.dispatch(press('ArrowRight', { focus: 4 }))).toBe(false);
    control.onElementCreated(element(4));
    expect(control.owns(4)).toBe(true);
    expect(keys.dispatch(press('ArrowRight', { focus: 4 }))).toBe(true);
    expect(keys.dispatch(press('ArrowRight', { focus: 5 }))).toBe(false);
    expect(got).toEqual(['ArrowRight']);
  });

  it('serves several elements of one control: the two halves of a stepper', () => {
    const keys = new GlassKeys();
    let got = 0;
    const control = new GlassFocusKeys(() => {
      got += 1;
      return true;
    }, keys);
    control.setElements([element(4), element(6)]);
    keys.dispatch(press('ArrowUp', { focus: 4 }));
    keys.dispatch(press('ArrowUp', { focus: 6 }));
    expect(got).toBe(2);
    control.onElementDestroyed(element(4));
    expect(keys.dispatch(press('ArrowUp', { focus: 4 }))).toBe(false);
    expect(keys.dispatch(press('ArrowUp', { focus: 6 }))).toBe(true);
  });

  it('is out of the keys once its last element is gone, and back in when it is rendered again', () => {
    const keys = new GlassKeys();
    const control = new GlassFocusKeys(() => true, keys);
    control.onElementCreated(element(4));
    control.onElementDestroyed(element(4));
    control.onElementDestroyed(element(4));
    expect(control.owns(4)).toBe(false);
    expect(keys.dispatch(press('ArrowUp', { focus: 4 }))).toBe(false);
    control.onElementCreated(element(8));
    expect(keys.dispatch(press('ArrowUp', { focus: 8 }))).toBe(true);
  });
});
