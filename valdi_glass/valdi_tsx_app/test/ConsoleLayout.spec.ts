import 'jasmine/src/jasmine';
import { planRun } from 'valdi_tsx_app/src/console/AgentRun';
import { consoleLayout, ConsolePanel, ConsoleRows, effortKnob } from 'valdi_tsx_app/src/console/ConsoleLayout';
import { gapBetween, motherRect, NECK_REACH, Rect } from 'valdi_tsx_app/src/liquid/LiquidGeometry';

const STAGE = { width: 393, height: 852, bottomInset: 34, keyboardInset: 0, top: 110 };
const PANELS: ConsolePanel[] = ['none', 'tools', 'access', 'effort', 'context', 'ask', 'danger', 'changes', 'voice'];
const at = (rows: ConsoleRows, panel: ConsolePanel = 'none', working = false, editing = false) =>
  consoleLayout({ rows, panel, working, editing }, STAGE);
const contains = (outer: Rect, inner: Rect): boolean =>
  inner.left >= outer.left &&
  inner.top >= outer.top &&
  inner.left + inner.width <= outer.left + outer.width &&
  inner.top + inner.height <= outer.top + outer.height;

describe('the layout of the console', () => {
  it('always has a place for the tabs, apart from the composer', () => {
    (['both', 'composer', 'tabs'] as const).forEach(rows =>
      PANELS.forEach(panel =>
        [false, true].forEach(working => {
          const { tabs, composer } = at(rows, panel, working);
          expect(tabs.width).toBeGreaterThan(43);
          expect(gapBetween(tabs, composer)).toBeGreaterThan(NECK_REACH);
        }),
      ),
    );
  });

  it('takes the tabs in only while something is written', () => {
    const { tabs, composer } = at('composer', 'none', false, true);
    expect(contains(composer, tabs)).toBe(true);
  });

  it('keeps the tabs in their corner', () => {
    const base = motherRect(STAGE);
    (['both', 'composer', 'tabs'] as const).forEach(rows => {
      const { tabs } = at(rows);
      expect(tabs.left).toBe(base.left);
      expect(tabs.top + tabs.height).toBe(base.top + base.height);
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
