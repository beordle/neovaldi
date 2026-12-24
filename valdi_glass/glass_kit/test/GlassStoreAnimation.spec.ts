import { GlassKeyboardProvider, GlassKeyboardStore } from 'glass_kit/src/GlassKeyboard';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassStore, GlassStoreReader } from 'glass_kit/src/GlassStore';
import 'jasmine/src/jasmine';
import { AnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component } from 'valdi_core/src/Component';
import { ComponentPrototype } from 'valdi_core/src/ComponentPrototype';
import { IRendererDelegate } from 'valdi_core/src/IRendererDelegate';
import { Renderer } from 'valdi_core/src/Renderer';

// These specs run Valdi's own renderer, with a delegate that records where an animation starts
// and ends in place of the native side, so that what they show is the renderer's own order of
// a render pass, the renders it queues, and an animation.

const VALUE_KEY = { keyName: 'Value' };
const VALUE_PROVIDER = { getProviderKey: () => VALUE_KEY };
const SLIDE: AnimationOptions = { duration: 0.2 };

/** What happened, in order: 'animation:start', 'animation:end', and the value each reader render showed. */
let events: string[];
let store: GlassStore<number>;

function recordingDelegate(): IRendererDelegate {
  const ignore = (): void => {};
  const recorded: { [name: string]: unknown } = {
    onAnimationStart: () => events.push('animation:start'),
    onAnimationEnd: () => events.push('animation:end'),
    getNativeNode: () => undefined,
    getCachedElementFrame: () => undefined,
  };
  // Everything else the renderer tells its delegate is of no interest here.
  return new Proxy(recorded, { get: (target, name: string) => target[name] ?? ignore }) as unknown as IRendererDelegate;
}

/** A control that shows the store. */
class Reader extends Component {
  private readonly value = new GlassStoreReader<number>(this, VALUE_PROVIDER);

  $getProviderSource = () => ({ hasValue: (key: unknown) => key === VALUE_KEY, getValue: () => store });

  onRender(): void {
    events.push(`render:${this.value.read()}`);
  }
}

interface ParentViewModel {
  value: number;
  how: 'animate around set' | 'animation handed to set' | 'unanimated';
}

const READER_PROTOTYPE = ComponentPrototype.instanceWithNewId();
const PARENT_PROTOTYPE = ComponentPrototype.instanceWithNewId();

/** A parent that passes what it is given on to the store as its view model changes: inside a render pass. */
class Parent extends Component<ParentViewModel> {
  onViewModelUpdate(): void {
    const { value, how } = this.viewModel;
    if (how === 'animate around set') {
      this.animate(SLIDE, () => store.set(value));
    } else {
      store.set(value, how === 'unanimated' ? undefined : SLIDE);
    }
  }

  onRender(): void {
    const renderer = this.renderer as Renderer;
    renderer.beginComponent(Reader, READER_PROTOTYPE);
    renderer.endComponent();
  }
}

function mount(): { renderer: Renderer; give: (viewModel: ParentViewModel) => void } {
  const renderer = new Renderer('spec', undefined, recordingDelegate());
  const give = (viewModel: ParentViewModel): void => {
    renderer.renderRootComponent(Parent, PARENT_PROTOTYPE, viewModel, {});
  };
  return { renderer, give };
}

describe('a store set with an animation', () => {
  beforeEach(() => {
    events = [];
    store = new GlassStore(0);
  });

  it('renders its readers inside the animation when set from a handler', () => {
    const { give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    store.set(1, SLIDE);
    expect(events).toEqual(['animation:start', 'render:1', 'animation:end']);
  });

  it('renders its readers inside the animation when set from a parent that is rendering', () => {
    const { give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    give({ value: 1, how: 'animation handed to set' });
    expect(events).toEqual(['animation:start', 'render:1', 'animation:end']);
  });

  it('enters one animation in each renderer that has readers', () => {
    const { renderer, give } = mount();
    give({ value: 0, how: 'unanimated' });
    mount().give({ value: 0, how: 'unanimated' });
    events = [];
    store.set(1, SLIDE);
    // One animation for each renderer that has readers, not one for each reader.
    expect(events).toEqual(['animation:start', 'render:1', 'animation:end', 'animation:start', 'render:1', 'animation:end']);
    expect(renderer.began).toBe(false);
  });

  it('does not render a reader that was destroyed before the renderer was free', () => {
    const { renderer, give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    renderer.batchUpdates(() => {
      store.set(1, SLIDE);
      renderer.renderRoot(() => {});
    });
    expect(events).toEqual(['animation:start', 'animation:end']);
  });

  it('renders its readers unanimated when no animation is given', () => {
    const { give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    give({ value: 1, how: 'unanimated' });
    expect(events).toEqual(['render:1']);
  });
});

describe('an animate around a set, which is what handing the animation to set replaces', () => {
  beforeEach(() => {
    events = [];
    store = new GlassStore(0);
  });

  it('reaches the readers when the set is made from a handler', () => {
    const { renderer, give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    renderer.animate(SLIDE, () => store.set(1));
    expect(events).toEqual(['animation:start', 'render:1', 'animation:end']);
  });

  it('has ended before the readers render when the set is made from a parent that is rendering', () => {
    const { give } = mount();
    give({ value: 0, how: 'unanimated' });
    events = [];
    give({ value: 1, how: 'animate around set' });
    expect(events).toEqual(['animation:start', 'animation:end', 'render:1']);
  });
});

describe('GlassKeyboardStore', () => {
  it('moves the field being edited on the settle spring, wherever the keyboard is reported from', () => {
    const keyboard = new GlassKeyboardStore();
    const animations: unknown[] = [];
    let renders = 0;
    const renderer = {
      onRenderComplete: (callback: () => void) => callback(),
      animate: (options: unknown, block: () => void) => {
        animations.push(options);
        block();
      },
    };
    const owner = {
      renderer,
      $getProviderSource: () => ({ hasValue: (key: unknown) => key === GlassKeyboardProvider.getProviderKey(), getValue: () => keyboard }),
      registerDisposable: () => true,
      isDestroyed: () => false,
      scheduleRender: () => {
        renders++;
      },
    } as unknown as Component;
    new GlassStoreReader(owner, GlassKeyboardProvider).read();

    keyboard.report({ top: 500, fieldBottom: 620, cover: 300 });
    expect(animations).toEqual([GlassMotion.settle]);
    expect(renders).toBe(1);
    // The same keyboard reported again is no change.
    keyboard.report({ top: 500, fieldBottom: 620, cover: 300 });
    expect(renders).toBe(1);
    keyboard.report(undefined);
    expect(animations).toEqual([GlassMotion.settle, GlassMotion.settle]);
    expect(renders).toBe(2);
  });
});
