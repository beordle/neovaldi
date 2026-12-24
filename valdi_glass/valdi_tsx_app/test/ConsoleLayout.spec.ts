import 'jasmine/src/jasmine';
import { planRun } from 'valdi_tsx_app/src/console/AgentRun';
import { consoleLayout, ConsolePanel, ConsoleRows, effortKnob } from 'valdi_tsx_app/src/console/ConsoleLayout';
import { gapBetween, motherRect, NECK_REACH, Rect } from 'valdi_tsx_app/src/liquid/LiquidGeometry';
import { PassageStyle, rowPassage } from 'valdi_tsx_app/src/console/RowPassage';

const STAGE = { width: 393, height: 852, bottomInset: 34, keyboardInset: 0, top: 110 };
const PANELS: ConsolePanel[] = ['none', 'tools', 'access', 'effort', 'context', 'ask', 'danger', 'changes', 'voice'];
const at = (rows: ConsoleRows, panel: ConsolePanel = 'none', working = false, editing = false) =>
  consoleLayout({ rows, panel, working, editing, style: 'draw' }, STAGE);
const contains = (outer: Rect, inner: Rect): boolean =>
  inner.left >= outer.left &&
  inner.top >= outer.top &&
  inner.left + inner.width <= outer.left + outer.width &&
  inner.top + inner.height <= outer.top + outer.height;

describe('the layout of the console', () => {
  it('always has a place for the tabs, big enough to press', () => {
    (['both', 'composer', 'tabs'] as const).forEach(rows =>
      PANELS.filter(panel => panel !== 'voice').forEach(panel => {
        const { face } = at(rows, panel);
        expect(face.shown).toBe(true);
        expect(face.rect.width).toBeGreaterThan(43);
        expect(face.rect.height).toBeGreaterThan(43);
      }),
    );
    expect(at('composer', 'none', false, true).face.shown).toBe(false);
  });

  it('has the bar in the composer when there is one row, and out of its reach when there are two', () => {
    const one = at('composer');
    expect(contains(one.composer, one.tabs)).toBe(true);
    (['both', 'tabs'] as const).forEach(rows => {
      const { tabs, composer } = at(rows);
      expect(gapBetween(tabs, composer)).toBeGreaterThan(NECK_REACH);
    });
  });

  it('grows every panel out of the composer and on the screen', () => {
    PANELS.filter(panel => panel !== 'none' && panel !== 'voice').forEach(panel =>
      [false, true].forEach(working => {
        const layout = at('composer', panel, working);
        const root = working && panel === 'context' ? layout.stop : layout.composer;
        expect(gapBetween(layout.panel, root)).toBe(0);
        expect(layout.panel.top).toBeLessThan(layout.composer.top);
        expect(layout.panel.left + layout.panel.width).toBeLessThan(STAGE.width - 16);
      }),
    );
  });

  it('joins the stop button and the taking of changes by a neck', () => {
    const working = at('composer', 'none', true);
    expect(gapBetween(working.composer, working.stop)).toBeLessThan(NECK_REACH);
    expect(gapBetween(working.composer, working.stop)).toBeGreaterThan(0);
    const changes = at('composer', 'changes');
    expect(gapBetween(changes.panel, changes.second)).toBeLessThan(NECK_REACH);
  });

  it('hides what is not out inside the composer', () => {
    const { composer, stop, panel, second, third } = at('composer');
    [stop, panel, second, third].forEach(rect => expect(contains(composer, rect)).toBe(true));
  });

  it('swells the effort panel within its ends', () => {
    const { panel } = at('composer', 'effort');
    [0, 0.5, 1].forEach(value => {
      const knob = effortKnob(panel, value);
      expect(knob.left).toBeGreaterThan(panel.left);
      expect(knob.left + knob.width).toBeLessThan(panel.left + panel.width);
      expect(knob.top).toBeLessThan(panel.top);
    });
  });
});

describe('the passage between one row and two', () => {
  const STYLES: PassageStyle[] = ['draw', 'drip', 'press', 'beads'];
  const row = motherRect(STAGE);

  it('joins the rows by glass on the way, in every style and both ways', () => {
    STYLES.forEach(style =>
      [true, false].forEach(gathering => {
        const joined = rowPassage(style, gathering, row).some(
          ({ pose }) => pose !== undefined && [pose.bar, ...pose.beads].some(
            piece => !contains(pose.composer, piece) && gapBetween(piece, pose.composer) < NECK_REACH,
          ),
        );
        expect(joined).toBe(true);
      }),
    );
  });

  it('ends at rest, sooner than half a second', () => {
    STYLES.forEach(style =>
      [true, false].forEach(gathering => {
        const steps = rowPassage(style, gathering, row);
        expect(steps[0].after).toBe(0);
        expect(steps[steps.length - 1].pose).toBeUndefined();
        expect(steps.reduce((sum, step) => sum + step.after, 0)).toBeLessThan(520);
      }),
    );
  });

  it('keeps every piece on the screen', () => {
    STYLES.forEach(style =>
      [true, false].forEach(gathering =>
        rowPassage(style, gathering, row).forEach(({ pose }) =>
          (pose === undefined ? [] : [pose.composer, pose.bar, ...pose.beads]).forEach(piece => {
            expect(piece.left).toBeGreaterThan(15);
            expect(piece.left + piece.width).toBeLessThan(STAGE.width - 15);
            expect(piece.top + piece.height).toBeLessThan(STAGE.height - STAGE.bottomInset + 1);
          }),
        ),
      ),
    );
  });
});

describe('the run of the pretended agent', () => {
  it('asks what its access calls for, and always about a danger', () => {
    const asks = (access: 'read' | 'ask' | 'free') => planRun(access).filter(step => step.kind === 'ask');
    expect(asks('read').length).toBe(0);
    expect(asks('ask').length).toBe(2);
    expect(asks('free').every(step => step.kind === 'ask' && step.danger)).toBe(true);
    expect(asks('free').length).toBe(1);
  });

  it('changes nothing when it may only read', () => {
    expect(planRun('read').some(step => step.kind === 'changes')).toBe(false);
  });
});
