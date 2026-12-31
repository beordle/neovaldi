import 'jasmine/src/jasmine';
import { REFRESH_PULL, pullOf, refreshProgress, startsRefresh } from 'glass_kit/src/GlassRefresh';
import { GlassSwipeReach, swipeActionsFrame, swipeCommit, swipeFollow, swipeOffsetOf, swipeRest } from 'glass_kit/src/GlassSwipe';

const reach: GlassSwipeReach = { leading: 72, trailing: 144, width: 360, fullLeading: false, fullTrailing: true };

describe('GlassSwipe', () => {
  it('follows the finger as far as there are actions, and stretches past them', () => {
    expect(swipeFollow(-100, reach)).toBe(-100);
    expect(swipeFollow(60, reach)).toBe(60);
    const stretched = swipeFollow(200, reach);
    expect(stretched).toBeGreaterThan(72);
    expect(stretched).toBeLessThan(200);
  });

  it('follows across the row on a side a full swipe acts on', () => {
    expect(swipeFollow(-300, reach)).toBe(-300);
    expect(swipeCommit(-300, reach)).toBe('trailing');
    expect(swipeCommit(-150, reach)).toBeUndefined();
    expect(swipeCommit(300, reach)).toBeUndefined();
  });

  it('does not take actions that reach far on a narrow row for a full swipe', () => {
    const narrow = { ...reach, width: 200 };
    expect(swipeCommit(-144, narrow)).toBeUndefined();
    expect(swipeCommit(-210, narrow)).toBe('trailing');
  });

  it('acts on nothing before the row is laid out', () => {
    expect(swipeCommit(-500, { ...reach, width: 0 })).toBeUndefined();
  });

  it('opens past part of the way, or when flicked there', () => {
    expect(swipeRest(-30, 0, reach)).toBeUndefined();
    expect(swipeRest(-30, -60, reach)).toBe('trailing');
    expect(swipeRest(-90, 0, reach)).toBe('trailing');
    expect(swipeRest(40, 0, reach)).toBe('leading');
  });

  it('closes on a flick back, and does not go through to the other side', () => {
    expect(swipeRest(-90, 400, reach)).toBeUndefined();
  });

  it('stays closed on a side without actions', () => {
    expect(swipeRest(40, 40, { ...reach, leading: 0 })).toBeUndefined();
    expect(swipeOffsetOf('trailing', reach)).toBe(-144);
    expect(swipeOffsetOf(undefined, reach)).toBe(0);
  });

  it('grows the actions into the room there is, and widens them past their own', () => {
    expect(swipeActionsFrame(0, 144)).toEqual({ width: 144, scale: 0 });
    expect(swipeActionsFrame(72, 144)).toEqual({ width: 144, scale: 0.5 });
    expect(swipeActionsFrame(200, 144)).toEqual({ width: 200, scale: 1 });
    expect(swipeActionsFrame(-3, 144).scale).toBe(0);
    expect(swipeActionsFrame(20, 0).scale).toBe(0);
  });
});

describe('GlassRefresh', () => {
  it('counts only what is past the top', () => {
    expect(pullOf(120)).toBe(0);
    expect(pullOf(-20)).toBe(20);
    expect(refreshProgress(REFRESH_PULL * 3)).toBe(1);
  });

  it('starts once pulled far enough, and not again while it runs', () => {
    expect(startsRefresh(-REFRESH_PULL + 1, false)).toBe(false);
    expect(startsRefresh(-REFRESH_PULL, false)).toBe(true);
    expect(startsRefresh(-REFRESH_PULL, true)).toBe(false);
  });
});
