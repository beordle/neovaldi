import { GlassKeyboardProvider, GlassKeyboardStore } from 'glass_kit/src/GlassKeyboard';
import { GLASS_CONTROL_SIZES, GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPresenceProvider, GlassPresenceStore } from 'glass_kit/src/GlassStore';
import { EditingComponent, EditingState, EditingViewModel, liftAbove, textAreaLayout } from 'glass_kit/src/GlassTextEditing';
import { lightGlassTheme } from 'glass_kit/src/GlassTheme';
import 'jasmine/src/jasmine';
import { EditTextBeginEvent, EditTextEndEvent, EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';

const THEME = lightGlassTheme();
const GAP = GLASS_METRICS.space(3);
const NO_EVENT = {} as EditTextEvent & EditTextBeginEvent & EditTextEndEvent;

/** A control that renders nothing, inside a keyboard provider and a presence, with its element stood in for. */
class SpecControl extends EditingComponent<EditingViewModel, TextFieldInteractive> {
  readonly keyboardStore = new GlassKeyboardStore();
  readonly presence = new GlassPresenceStore(true);
  /** The values the element's `focused` was given. */
  readonly focusedValues: unknown[] = [];
  readonly focusChanges: boolean[] = [];
  readonly texts: string[] = [];

  constructor(viewModel: Partial<EditingViewModel> = {}) {
    super(undefined as any, undefined as any, undefined as any);
    const provided = new Map<unknown, unknown>([
      [GlassKeyboardProvider.getProviderKey(), this.keyboardStore],
      [GlassPresenceProvider.getProviderKey(), this.presence],
    ]);
    const element = { setAttribute: (_name: string, value: unknown) => this.focusedValues.push(value) };
    Object.assign(this, {
      viewModel: {
        value: '',
        onChange: (text: string) => this.texts.push(text),
        onFocusChange: (focused: boolean) => this.focusChanges.push(focused),
        theme: THEME,
        ...viewModel,
      },
      $getProviderSource: () => ({
        hasValue: (key: unknown) => provided.has(key),
        getValue: (key: unknown) => provided.get(key),
      }),
      registerDisposable: () => true,
      isDestroyed: () => false,
      scheduleRender: () => undefined,
      animate: (_options: unknown, change: () => void) => change(),
      setState: (state: Partial<EditingState>) => {
        this.state = { ...this.state, ...state };
      },
    });
    this.input.single = () => element as any;
  }

  get element() {
    return this.textAttributes(THEME);
  }

  surface(below = 0) {
    return this.surfaceAttributes(THEME, below);
  }

  onRender(): void {}
}

describe('the glass of a field being edited', () => {
  it('rises until the gap is between its bottom and the keyboard, and never sinks', () => {
    expect(liftAbove({ top: 500, fieldBottom: 600, cover: 300 }, 0)).toBe(100 + GAP);
    expect(liftAbove({ top: 500, fieldBottom: 600, cover: 300 }, 14)).toBe(114 + GAP);
    expect(liftAbove({ top: 500, fieldBottom: 500 - GAP, cover: 300 }, 0)).toBe(0);
    expect(liftAbove({ top: 500, fieldBottom: 100, cover: 300 }, 14)).toBe(0);
    expect(liftAbove(undefined, 14)).toBe(0);
  });

  it('stays where it is unless it is edited, and when it is told not to avoid the keyboard', () => {
    const control = new SpecControl();
    control.keyboardStore.report({ top: 500, fieldBottom: 600, cover: 300 });
    expect(control.surface().translationY).toBeCloseTo(0);
    control.element.onEditBegin();
    expect(control.surface().translationY).toBe(-100 - GAP);
    control.element.onEditEnd();
    expect(control.surface().translationY).toBeCloseTo(0);

    const still = new SpecControl({ avoidsKeyboard: false });
    still.keyboardStore.report({ top: 500, fieldBottom: 600, cover: 300 });
    still.element.onEditBegin();
    expect(still.surface().translationY).toBeCloseTo(0);
  });

  it('shows that it is edited', () => {
    const control = new SpecControl();
    expect(control.surface().glassTint).toBe(THEME.surfaceTint);
    control.element.onEditBegin();
    expect(control.surface().glassTint).toBe(THEME.focusTint);
  });
});

describe('editing', () => {
  it('reports the focus and the text to the owner', () => {
    const control = new SpecControl();
    control.element.onEditBegin();
    control.element.onChange({ ...NO_EVENT, text: 'a\nb' });
    control.element.onEditEnd();
    expect(control.focusChanges).toEqual([true, false]);
    expect(control.texts).toEqual(['a\nb']);
    // The person ended it: the element is told nothing.
    expect(control.focusedValues).toEqual([]);
  });

  it('is ended once when the part it is in goes away, and can be again the next time', () => {
    const control = new SpecControl();
    for (let time = 1; time <= 2; time++) {
      control.element.onEditBegin();
      control.presence.set(false);
      expect(control.focusedValues.length).toBe(2 * time - 1);
      expect(control.focusChanges.length).toBe(2 * time - 1);
      control.element.onEditEnd();
      control.presence.set(true);
    }
    expect(control.focusedValues).toEqual([false, undefined, false, undefined]);
    expect(control.focusChanges).toEqual([true, false, true, false]);
  });

  it('is not ended where nothing is edited', () => {
    const control = new SpecControl();
    control.element.onEditBegin();
    control.element.onEditEnd();
    control.presence.set(false);
    expect(control.focusedValues).toEqual([]);
  });
});

describe('the text element', () => {
  it('is dimmed and said to be disabled only when it is', () => {
    const { opacity, accessibilityStateDisabled } = new SpecControl({ enabled: false }).element;
    expect(opacity).toBe(THEME.disabledOpacity);
    expect(accessibilityStateDisabled).toBe(true);
    expect(new SpecControl().element.opacity).toBeUndefined();
  });

  it('is called by its placeholder unless it has a label', () => {
    expect(new SpecControl({ placeholder: 'Search' }).element.accessibilityLabel).toBe('Search');
    expect(new SpecControl({ placeholder: 'Search', accessibilityLabel: 'Query' }).element.accessibilityLabel).toBe('Query');
  });
});

describe('the layout of a text area', () => {
  const line = GLASS_METRICS.type.input.height;

  it('is a text field with one line, and grows by whole lines', () => {
    const { inset, minTextHeight, maxTextHeight } = textAreaLayout(1, 4);
    expect(minTextHeight + 2 * inset).toBe(GLASS_CONTROL_SIZES.textField.height);
    expect(maxTextHeight - minTextHeight).toBe(3 * line);
  });

  it('has at least one line, and room for the least number whatever the most is', () => {
    expect(textAreaLayout(0, 0).maxTextHeight).toBe(line);
    expect(textAreaLayout(5, 2).maxTextHeight).toBe(5 * line);
    expect(textAreaLayout(2.4, 3.6).minTextHeight).toBe(2 * line);
  });
});
