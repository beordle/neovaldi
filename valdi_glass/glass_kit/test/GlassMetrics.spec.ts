import {
  DEFAULT_METRICS_BASE,
  GLASS_CONTROL_SIZES,
  GLASS_METRICS,
  concentricRadius,
  lineHeight,
  makeGlassMetrics,
  touchArea,
  touchExtension,
} from 'glass_kit/src/GlassMetrics';
import 'jasmine/src/jasmine';

/** Every number under `sizes`, by its path. */
function leaves(sizes: object, path = ''): { [path: string]: number } {
  const found: { [path: string]: number } = {};
  const fields = sizes as { [name: string]: unknown };
  for (const name of Object.keys(fields)) {
    const value = fields[name];
    const at = path.length === 0 ? name : `${path}.${name}`;
    if (typeof value === 'number') {
      found[at] = value;
    } else if (typeof value === 'object' && value !== null) {
      Object.assign(found, leaves(value, at));
    }
  }
  return found;
}

describe('the metric scale', () => {
  it('makes every padding, gap, height and bar a whole number of units, at any unit', () => {
    for (const unit of [4, 5, 6]) {
      const metrics = makeGlassMetrics({ ...DEFAULT_METRICS_BASE, unit });
      const sizes = { ...leaves(metrics.spacing, 'spacing'), ...leaves(metrics.height, 'height'), ...leaves(metrics.bar, 'bar') };
      expect(Object.keys(sizes).filter(path => sizes[path] % unit !== 0)).toEqual([]);
      expect(metrics.space(3)).toBe(3 * unit);
    }
  });

  it('derives the nested radii from the card radius by the concentric rule', () => {
    const { radius, spacing, base } = GLASS_METRICS;
    expect(radius.card).toBe(base.cardRadius);
    expect(radius.panel).toBe(base.cardRadius + base.unit);
    expect(radius.inset).toBe(concentricRadius(radius.card, spacing.cardPadding));
    expect(radius.row).toBe(concentricRadius(radius.panel, spacing.menuPadding));
    expect(concentricRadius(8, 12)).toBe(base.minRadius);
  });

  it('has a height for a floating bar and a type size for typed text, each by the rule of its group', () => {
    const { height, type, base } = GLASS_METRICS;
    expect(height.bar).toBe(12 * base.unit);
    expect(type.input.font).toBe(`system ${base.typeSize + 2}`);
    expect(type.input.height).toBe(lineHeight(base.typeSize + 2));
    // A denser base moves both.
    const dense = makeGlassMetrics({ ...DEFAULT_METRICS_BASE, unit: 5, typeSize: 12 });
    expect(dense.height.bar).toBe(60);
    expect(dense.type.input.font).toBe('system 14');
  });

  it('sets every line box on an even number of points', () => {
    const { type } = GLASS_METRICS;
    const styles = type as unknown as { [role: string]: { height: number } };
    expect(Object.keys(styles).filter(role => styles[role].height % 2 !== 0)).toEqual([]);
  });

  it('brings a control drawn smaller than a touch target up to one, and leaves a larger one alone', () => {
    const { touch } = GLASS_METRICS.height;
    expect(touchExtension(28)).toBe((touch - 28) / 2);
    expect(touchExtension(touch)).toBe(0);
    expect(touchExtension(60)).toBe(0);
    expect(touchArea(28, 60)).toEqual({ touchAreaExtensionTop: 0, touchAreaExtensionBottom: 0, touchAreaExtensionLeft: 8, touchAreaExtensionRight: 8 });
  });
});

/**
 * The sizes of the kit's controls that are not whole numbers of units, each with the two values
 * on the scale it lies between. They are kept to the pixel until it is decided which way each
 * moves; this list is where that decision is waited for, and the kit guide repeats it.
 */
const OFF_SCALE: { [path: string]: { value: number; below: number; above: number } } = {
  'toggle.height': { value: 30, below: 28, above: 32 },
  'toggle.knobInset': { value: 2, below: 0, above: 4 },
  'tabBar.lens': { value: 38, below: 36, above: 40 },
  'textField.height': { value: 50, below: 48, above: 52 },
  'textField.paddingLeading': { value: 18, below: 16, above: 20 },
  'textField.paddingTrailing': { value: 10, below: 8, above: 12 },
  'segmentedControl.inset': { value: 3, below: 0, above: 4 },
  'actionSheet.cancelHeight': { value: 54, below: 52, above: 56 },
  'sheet.grabberHeight': { value: 5, below: 4, above: 8 },
  'sheet.grabberGap': { value: 14, below: 12, above: 16 },
};

describe('the sizes of the controls drawn at one size', () => {
  const sizes = leaves(GLASS_CONTROL_SIZES);
  const unit = GLASS_METRICS.base.unit;

  it('are on the scale, but for the ones listed as waiting for a decision', () => {
    const off = Object.keys(sizes).filter(path => sizes[path] % unit !== 0);
    expect(off.sort()).toEqual(Object.keys(OFF_SCALE).sort());
  });

  it('keep each off-scale size to the pixel, between its two neighbours on the scale', () => {
    for (const path of Object.keys(OFF_SCALE)) {
      const { value, below, above } = OFF_SCALE[path];
      expect(sizes[path]).toBe(value);
      expect(below).toBe(Math.floor(value / unit) * unit);
      expect(above).toBe(Math.ceil(value / unit) * unit);
    }
  });

  it('take what is on the scale from the scale', () => {
    const { height, space } = GLASS_METRICS;
    expect(GLASS_CONTROL_SIZES.tabBar.height).toBe(height.bar);
    expect(GLASS_CONTROL_SIZES.tabBar.padding).toBe(space(1));
    expect(GLASS_CONTROL_SIZES.toggle.width).toBe(space(13));
    expect(GLASS_CONTROL_SIZES.segmentedControl.height).toBe(height.menuRow);
  });

  it('are what the controls were drawn at before they were named', () => {
    expect(GLASS_CONTROL_SIZES).toEqual({
      toggle: { width: 52, height: 30, knobInset: 2, pressedKnobWidth: 32 },
      tabBar: { height: 48, padding: 4, lens: 38 },
      textField: { height: 50, paddingLeading: 18, paddingTrailing: 10 },
      segmentedControl: { height: 40, inset: 3 },
      actionSheet: { cancelHeight: 54 },
      sheet: { margin: 12, grabberWidth: 44, grabberHeight: 5, grabberGap: 14 },
    });
  });
});
