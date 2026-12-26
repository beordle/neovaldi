import { dragBeginsAlong, DragGesture, DragGestureConfig, DragRelease, DragStart, dragTakenByScroll } from 'glass_kit/src/GlassDrag';
import { INTERACTION_QUIET_MS, glassInteraction } from 'glass_kit/src/GlassInteraction';
import 'jasmine/src/jasmine';
import { Component } from 'valdi_core/src/Component';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';

// A drag needs three things of its component: whether it is still there, its animations, which
// here run at once, and a place for what is to be undone when it is destroyed.
const owner = {
  isDestroyed: () => false,
  registerDisposable: () => true,
  animate: (_options: unknown, changes: () => void) => changes(),
} as unknown as Component;

const FRAME = 1 / 60;

function touch(state: TouchEventState, x: number, y: number, eventTime: number): TouchEvent {
  return { state, x, y, absoluteX: 100 + x, absoluteY: 400 + y, eventTime } as TouchEvent;
}

function dragEvent(state: TouchEventState, absoluteX: number, absoluteY: number): DragEvent {
  return { state, x: 0, y: 0, absoluteX, absoluteY, deltaX: 0, deltaY: 0, eventTime: 0 } as unknown as DragEvent;
}

interface Recorded {
  gesture: DragGesture;
  ends: DragRelease[];
  cancels: DragRelease[];
  moves: number;
}

function record(config: Partial<DragGestureConfig> = {}, cancellable = true): Recorded {
  const recorded: Recorded = { ends: [], cancels: [], moves: 0 } as unknown as Recorded;
  recorded.gesture = new DragGesture(owner, {
    onMove: () => {
      recorded.moves++;
    },
    onEnd: release => recorded.ends.push(release),
    onCancel: cancellable ? release => recorded.cancels.push(release) : undefined,
    ...config,
  });
  return recorded;
}

/** A finger landing at 0 and going right at `speed` points per second for `frames` frames from `start`. */
function run(recorded: Recorded, speed: number, frames: number, start = 0, from = 0): { x: number; time: number } {
  const onTouch = recorded.gesture.handlers.onTouch!;
  let x = from;
  let time = start;
  for (let frame = 0; frame < frames; frame++) {
    time += FRAME;
    x += speed * FRAME;
    onTouch(touch(TouchEventState.Changed, x, 0, time));
  }
  return { x, time };
}

describe('DragGesture', () => {
  describe('release velocity', () => {
    it('is the speed of a steady drag', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      const { x, time } = run(recorded, 600, 20);
      onTouch(touch(TouchEventState.Ended, x, 0, time));
      expect(recorded.ends.length).toBe(1);
      expect(recorded.ends[0].velocityX).toBeCloseTo(600, 3);
      expect(recorded.ends[0].velocityY).toBe(0);
      expect(recorded.ends[0].flickX).toBeCloseTo(72, 3);
    });

    it('is zero for a finger that rested before lifting', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      const { x, time } = run(recorded, 600, 20);
      onTouch(touch(TouchEventState.Ended, x, 0, time + 0.2));
      expect(recorded.ends[0].velocityX).toBe(0);
    });

    it('leaves out a rest, and what came before it, when the finger flicks after holding', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      // A slow drag one way, a second of holding, then a flick back the other way.
      const slow = run(recorded, 60, 30);
      const flick = run(recorded, -900, 4, slow.time + 1, slow.x);
      onTouch(touch(TouchEventState.Ended, flick.x, 0, flick.time));
      expect(recorded.ends[0].velocityX).toBeCloseTo(-900, 3);
    });

    it('measures a single move after a rest over one frame', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      onTouch(touch(TouchEventState.Changed, 12, 0, 2));
      onTouch(touch(TouchEventState.Ended, 12, 0, 2));
      expect(recorded.ends[0].velocityX).toBeCloseTo(12 / FRAME, 3);
    });

    it('stays bounded when the reports carry the same time', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 5));
      onTouch(touch(TouchEventState.Changed, 3, -80, 5));
      onTouch(touch(TouchEventState.Ended, 3, -80, 5));
      // 3 points over the 4 ms floor, and 80 points over it cut off at the cap.
      expect(recorded.ends[0].velocityX).toBeCloseTo(750, 3);
      expect(recorded.ends[0].velocityY).toBe(-8000);
    });
  });

  describe('a touch taken by the scroll', () => {
    it('is told from a lift by where it ended', () => {
      expect(dragTakenByScroll('horizontal', 2, 10)).toBe(true);
      expect(dragTakenByScroll('horizontal', -6, -9)).toBe(true);
      // Not as far as the scroll starts at.
      expect(dragTakenByScroll('horizontal', 1, 6)).toBe(false);
      // Further along the element than across it: the scroll never started.
      expect(dragTakenByScroll('horizontal', 40, 12)).toBe(false);
      expect(dragTakenByScroll('horizontal', 10, 10)).toBe(false);
      expect(dragTakenByScroll('vertical', 10, 2)).toBe(true);
      expect(dragTakenByScroll('vertical', 2, 10)).toBe(false);
    });

    it('cancels an element that declares its axis, with no velocity', () => {
      const recorded = record({ axis: 'horizontal' });
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 50, 10, 0));
      onTouch(touch(TouchEventState.Changed, 51, 15, FRAME));
      onTouch(touch(TouchEventState.Ended, 52, 21, 2 * FRAME));
      expect(recorded.ends.length).toBe(0);
      expect(recorded.cancels.length).toBe(1);
      expect(recorded.cancels[0].velocityY).toBe(0);
      expect(recorded.gesture.dragging).toBe(false);
    });

    it('ends a drag along the element as before', () => {
      const recorded = record({ axis: () => 'horizontal' });
      const onTouch = recorded.gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 50, 10, 0));
      onTouch(touch(TouchEventState.Ended, 110, 24, 0.3));
      expect(recorded.ends.length).toBe(1);
      expect(recorded.cancels.length).toBe(0);
    });

    it('ends an element with no axis, one that claims the scroll, and one with no cancel', () => {
      for (const recorded of [
        record(),
        record({ axis: 'horizontal', claimsScroll: true }),
        record({ axis: 'horizontal' }, false),
      ]) {
        const onTouch = recorded.gesture.handlers.onTouch!;
        onTouch(touch(TouchEventState.Started, 50, 10, 0));
        onTouch(touch(TouchEventState.Ended, 52, 30, 0.3));
        expect(recorded.ends.length).toBe(1);
        expect(recorded.cancels.length).toBe(0);
      }
    });
  });

  describe('a drag that begins on a move', () => {
    it('goes by axis and by direction', () => {
      expect(dragBeginsAlong(undefined, undefined, 3, -9)).toBe(true);
      expect(dragBeginsAlong('vertical', undefined, 3, -9)).toBe(true);
      expect(dragBeginsAlong('vertical', undefined, 9, -3)).toBe(false);
      expect(dragBeginsAlong('horizontal', undefined, 9, -3)).toBe(true);
      expect(dragBeginsAlong(undefined, 'down', 3, 9)).toBe(true);
      expect(dragBeginsAlong(undefined, 'down', 3, -9)).toBe(false);
      expect(dragBeginsAlong(undefined, 'down', 9, 3)).toBe(false);
      expect(dragBeginsAlong(undefined, 'up', 3, -9)).toBe(true);
      expect(dragBeginsAlong(undefined, 'left', -9, 3)).toBe(true);
      expect(dragBeginsAlong(undefined, 'left', 9, 3)).toBe(false);
      expect(dragBeginsAlong(undefined, 'right', 9, 3)).toBe(true);
      expect(dragBeginsAlong('vertical', 'up', 0, 10)).toBe(false);
      // An axis and a direction across it leave nothing.
      expect(dragBeginsAlong('horizontal', 'down', 3, 9)).toBe(false);
    });

    it('asks only when it is held to something', () => {
      expect(record({ begins: 'move' }).gesture.handlers.onDragPredicate).toBeUndefined();
      expect(record({ begins: 'move', axis: 'vertical' }).gesture.handlers.onDragPredicate).toBeDefined();
      expect(record({ begins: 'move', direction: 'down' }).gesture.handlers.onDragPredicate).toBeDefined();
      expect(record({ begins: 'move', enabled: () => true }).gesture.handlers.onDragPredicate).toBeDefined();
    });

    it('takes a finger going its way and leaves the others to the scroll', () => {
      let enabled = true;
      const { handlers } = record({ begins: 'move', direction: 'down', enabled: () => enabled }).gesture;
      const begins = (x: number, y: number) => handlers.onDragPredicate!(dragEvent(TouchEventState.Started, x, y));

      // Where the finger landed is not known yet.
      expect(begins(100, 420)).toBe(false);

      handlers.onTouchStart!(touch(TouchEventState.Started, 0, 0, 0));
      expect(begins(102, 411)).toBe(true);
      expect(begins(102, 389)).toBe(false);
      expect(begins(111, 402)).toBe(false);
      enabled = false;
      expect(begins(102, 411)).toBe(false);
      enabled = true;

      handlers.onTouchEnd!(touch(TouchEventState.Ended, 0, 0, 1));
      expect(begins(102, 411)).toBe(false);
    });

    it('tells where the finger landed, however far it had gone when the drag started', () => {
      const starts: DragStart[] = [];
      const { handlers } = record({ begins: 'move', onBegin: start => starts.push(start) }).gesture;
      handlers.onTouchStart!(touch(TouchEventState.Started, 0, 0, 0));
      handlers.onDrag!({ ...dragEvent(TouchEventState.Started, 130, 340), x: 80, y: 90 });
      expect(starts.length).toBe(1);
      expect([starts[0].x, starts[0].y]).toEqual([80, 90]);
      expect([starts[0].downX, starts[0].downY]).toEqual([50, 150]);
      expect([starts[0].deltaX, starts[0].deltaY]).toEqual([0, 0]);
    });

    it('asks a direction given as a function each time', () => {
      let direction: 'up' | undefined = 'up';
      const { handlers } = record({ begins: 'move', axis: 'vertical', direction: () => direction }).gesture;
      handlers.onTouchStart!(touch(TouchEventState.Started, 0, 0, 0));
      const down = dragEvent(TouchEventState.Started, 101, 412);
      expect(handlers.onDragPredicate!(down)).toBe(false);
      direction = undefined;
      expect(handlers.onDragPredicate!(down)).toBe(true);
    });
  });

  describe('a finger on the element', () => {
    let hoursOn = 0;

    beforeEach(() => {
      jasmine.clock().install();
      // Later than every touch of the specs before this one, so that this one is the only one.
      hoursOn++;
      jasmine.clock().mockDate(new Date(Date.now() + hoursOn * 3600000));
    });

    afterEach(() => {
      jasmine.clock().uninstall();
    });

    it('holds building back until it lifts, for a drag that begins on touch', () => {
      const recorded = record();
      const onTouch = recorded.gesture.handlers.onTouch!;
      let built = false;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      glassInteraction.whenIdle(() => {
        built = true;
      });
      jasmine.clock().tick(3000);
      expect(built).toBe(false);
      onTouch(touch(TouchEventState.Ended, 0, 0, 3));
      jasmine.clock().tick(INTERACTION_QUIET_MS);
      expect(built).toBe(true);
    });

    it('holds building back until it lifts, for a drag that begins on a move', () => {
      const recorded = record({ begins: 'move' });
      let built = false;
      recorded.gesture.handlers.onTouchStart!(touch(TouchEventState.Started, 0, 0, 0));
      glassInteraction.whenIdle(() => {
        built = true;
      });
      jasmine.clock().tick(3000);
      expect(built).toBe(false);
      recorded.gesture.handlers.onTouchEnd!(touch(TouchEventState.Ended, 0, 0, 3));
      jasmine.clock().tick(INTERACTION_QUIET_MS);
      expect(built).toBe(true);
    });
  });

  describe('an owner removed by what it does with the release', () => {
    /** A drag whose owner is destroyed by its `onEnd`, as a row that deletes itself when swiped away. */
    function removedByEnd(begins: 'touch' | 'move'): { gesture: DragGesture; presses: boolean[] } {
      let destroyed = false;
      const presses: boolean[] = [];
      const removable = {
        isDestroyed: () => destroyed,
        registerDisposable: () => true,
        animate: (_options: unknown, changes: () => void) => changes(),
      } as unknown as Component;
      const gesture = new DragGesture(removable, {
        begins,
        onPress: pressed => presses.push(pressed),
        onMove: () => {},
        onEnd: () => {
          destroyed = true;
        },
      });
      return { gesture, presses };
    }

    it('is not told that the press ended, for a drag that begins on touch', () => {
      const { gesture, presses } = removedByEnd('touch');
      const onTouch = gesture.handlers.onTouch!;
      onTouch(touch(TouchEventState.Started, 0, 0, 0));
      onTouch(touch(TouchEventState.Ended, 40, 0, 0.2));
      expect(presses).toEqual([true]);
    });

    it('is not told that the press ended, for a drag that begins on a move', () => {
      const { gesture, presses } = removedByEnd('move');
      gesture.handlers.onTouchStart!(touch(TouchEventState.Started, 0, 0, 0));
      gesture.handlers.onDrag!(dragEvent(TouchEventState.Started, 100, 400));
      gesture.handlers.onTouchEnd!(touch(TouchEventState.Ended, 40, 0, 0.2));
      expect(presses).toEqual([true]);
    });
  });
});
