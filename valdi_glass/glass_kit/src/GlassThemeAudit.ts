import { colorDistance, contrast, glassOver, lightness, luminance, renderedOver, withAlpha } from './GlassColor';
import { GLASS_CONTRAST, GLASS_DIMMING, GlassTheme, GlassThemeSeed, glassBackdrops } from './GlassTheme';
import { SERIES_DISTANCE } from './GlassSeriesColors';

/** One thing a theme draws on another, and the contrast the renderer gives the two. */
export interface GlassThemeCheck {
  /** What is drawn on what, as `secondaryText on platter`. */
  pair: string;
  /** Which end of the wallpaper is behind the glass: what it blurs to, or the end that works against text. */
  backdrop: 'middle' | 'hardest';
  /** The two colours as rendered. */
  foreground: string;
  ground: string;
  contrast: number;
  /**
   * The contrast the pair has to reach, or for a pair that says `(at most)`, stay under. For a scrim, `contrast` is
   * the share of its lightness the card keeps behind it, and `floor` the share it is to keep. For two series of a
   * chart, `contrast` is how different the two look (`colorDistance`), and `floor` how different they have to.
   */
  floor: number;
  passes: boolean;
}

/**
 * Every pair of colours a theme puts together, with the contrast the renderer gives each: text
 * on the surfaces it is set on, on-colours on their fills and tints, and the boundaries that
 * show where a control is. `makeGlassTheme` solves for these; this measures them again, from the
 * tokens alone, so it also judges a theme that was written by hand.
 */
export function auditGlassTheme(theme: GlassTheme, seed: GlassThemeSeed): GlassThemeCheck[] {
  const checks: GlassThemeCheck[] = [];
  const ends = glassBackdrops(seed);
  const middleCard = glassOver(theme.surfaceTint, ends.middle);

  const add = (pair: string, backdrop: 'middle' | 'hardest', foreground: string, ground: string, floor: number): void => {
    const reached = contrast(foreground, ground);
    checks.push({ pair, backdrop, foreground, ground, contrast: Math.round(reached * 100) / 100, floor, passes: reached >= floor - 0.005 });
  };

  // What shows through a panel is bounded from above, over the page's largest shapes.
  const pageShapes = [middleCard, glassOver(theme.surfaceTint, ends.hardest), ends.middle, ends.hardest, seed.accent, theme.destructive, theme.positive, theme.warning];
  const throughPanel = pageShapes.map(shape => renderedOver(theme.panelTint, shape));
  const ranked = throughPanel.slice().sort((a, b) => luminance(a) - luminance(b));
  const ghost = contrast(ranked[0], ranked[ranked.length - 1]);
  checks.push({
    pair: 'page shapes through panel (at most)',
    backdrop: 'middle',
    foreground: ranked[ranked.length - 1],
    ground: ranked[0],
    contrast: Math.round(ghost * 100) / 100,
    floor: GLASS_CONTRAST.ghost,
    passes: ghost <= GLASS_CONTRAST.ghost + 0.005,
  });
  // Text on a panel is judged on the lightest and the darkest the panel can show, over the page
  // or over the page under the scrim of an overlay that takes the screen.
  const dimmedPanels = pageShapes.map(shape => renderedOver(theme.panelTint, renderedOver(theme.modalScrim, shape)));
  const shown = [...throughPanel, ...dimmedPanels].sort((a, b) => luminance(a) - luminance(b));
  const panels = [shown[0], shown[shown.length - 1]];

  // A scrim dims a card of the page to the share of its lightness that its dimming names: no
  // less, or the page does not step back, and not much more, or it is no longer the page.
  // What is rendered has 256 steps, and half of one is a share of a dark card's lightness.
  const halfStep = 50 / 255 / lightness(middleCard);
  for (const [name, scrim, share] of [
    ['modalScrim', theme.modalScrim, GLASS_DIMMING.modal],
    ['sheetScrim', theme.sheetScrim, GLASS_DIMMING.sheet],
  ] as const) {
    const kept = lightness(renderedOver(scrim, middleCard)) / lightness(middleCard);
    checks.push({
      pair: `card behind ${name} (lightness kept)`,
      backdrop: 'middle',
      foreground: renderedOver(scrim, middleCard),
      ground: middleCard,
      contrast: Math.round(kept * 100) / 100,
      floor: share,
      passes: Math.abs(kept - share) <= 0.03 + halfStep,
    });
  }
  // Behind a sheet the page is still read.
  add(
    'primaryText on card behind sheetScrim',
    'middle',
    renderedOver(theme.sheetScrim, renderedOver(theme.primaryText, middleCard)),
    renderedOver(theme.sheetScrim, middleCard),
    GLASS_CONTRAST.text,
  );

  // The series of a chart stand out from the card and are told apart, those side by side also by the colour-blind.
  const apart = (pair: string, first: string, second: string, reached: number, floor: number): void => {
    checks.push({
      pair,
      backdrop: 'middle',
      foreground: first,
      ground: second,
      contrast: Math.round(reached * 100) / 100,
      floor,
      passes: reached >= floor - 0.005,
    });
  };
  theme.series.forEach((color, index) => {
    add(`series ${index + 1} against card`, 'middle', color, middleCard, GLASS_CONTRAST.boundary);
    theme.series.slice(0, index).forEach((other, place) => {
      apart(`series ${index + 1} told from series ${place + 1}`, color, other, colorDistance(color, other), SERIES_DISTANCE.seen);
    });
    if (index > 0) {
      const beside = theme.series[index - 1];
      apart(`series ${index + 1} beside series ${index}`, color, beside, colorDistance(color, beside), SERIES_DISTANCE.beside);
      for (const vision of ['protan', 'deutan'] as const) {
        apart(`series ${index + 1} beside series ${index} (${vision})`, color, beside, colorDistance(color, beside, vision), SERIES_DISTANCE.colorBlind);
      }
    }
  });

  for (const backdrop of ['middle', 'hardest'] as const) {
    const wallpaper = ends[backdrop];
    const card = glassOver(theme.surfaceTint, wallpaper);
    const platter = renderedOver(theme.platterFill, card);
    const track = renderedOver(theme.trackFill, card);
    const chrome = glassOver(theme.chromeTint, wallpaper);
    const control = renderedOver(theme.controlFill, card);
    const text = (name: string, color: string, grounds: Record<string, string>): void => {
      for (const ground of Object.keys(grounds)) {
        add(`${name} on ${ground}`, backdrop, renderedOver(color, grounds[ground]), grounds[ground], GLASS_CONTRAST.text);
      }
    };
    const surfaces = { card, platter, track, chrome, 'panel (lightest)': panels[1], 'panel (darkest)': panels[0] };
    text('primaryText', theme.primaryText, {
      ...surfaces,
      control,
      'glass control': glassOver(theme.controlTint, wallpaper),
      'glass track': glassOver(theme.trackTint, wallpaper),
    });
    text('secondaryText', theme.secondaryText, surfaces);
    // The content of a disabled control is made out on every surface a control is on, and sits
    // below secondary text wherever the two can meet.
    const disabled = withAlpha(theme.primaryText, theme.disabledOpacity);
    const controlGrounds: Record<string, string> = { ...surfaces, control, 'glass control': glassOver(theme.controlTint, wallpaper) };
    for (const ground of Object.keys(controlGrounds)) {
      add(`disabled content on ${ground}`, backdrop, renderedOver(disabled, controlGrounds[ground]), controlGrounds[ground], GLASS_CONTRAST.disabled);
    }
    const grounds: Record<string, string> = surfaces;
    for (const ground of Object.keys(grounds)) {
      const faint = contrast(renderedOver(disabled, grounds[ground]), grounds[ground]);
      const most = contrast(renderedOver(theme.secondaryText, grounds[ground]), grounds[ground]) / GLASS_CONTRAST.dimmed;
      checks.push({
        pair: `disabled content below secondaryText on ${ground} (at most)`,
        backdrop,
        foreground: renderedOver(disabled, grounds[ground]),
        ground: grounds[ground],
        contrast: Math.round(faint * 100) / 100,
        floor: Math.round(most * 100) / 100,
        passes: faint <= most + 0.005,
      });
    }
    for (const role of ['accentText', 'destructiveText', 'positiveText', 'warningText'] as const) {
      text(role, theme[role], { card, platter, chrome, 'panel (lightest)': panels[1], 'panel (darkest)': panels[0] });
    }
    const wash = renderedOver(theme.accentWash, card);
    text('primaryText', theme.primaryText, { accentWash: wash, 'focused field': glassOver(theme.focusTint, wallpaper) });
    // Under the pointer: the veil is told from the card, and what is on a hovered control still reads.
    const hovered = renderedOver(theme.hoverWash, card);
    add('hover wash against card', backdrop, hovered, card, GLASS_CONTRAST.hover);
    const hoveredPlatter = renderedOver(theme.platterHoverFill, card);
    text('primaryText', theme.primaryText, { 'hovered control': hovered, 'hovered platter': hoveredPlatter });
    // A recess under a finger is told from the recess at rest. Under the pointer it lies between
    // the two (GlassTheme.spec holds that order); a press on a hovered recess shows by its scale.
    add('pressed platter against platter', backdrop, renderedOver(theme.platterPressedFill, card), platter, GLASS_CONTRAST.press);
    // The focus ring stands out from whatever the focused control is on.
    add('focusRing against card', backdrop, theme.focusRing, card, GLASS_CONTRAST.boundary);
    add('focusRing against chrome', backdrop, theme.focusRing, chrome, GLASS_CONTRAST.boundary);
    add('focusRing against wallpaper', backdrop, theme.focusRing, wallpaper, backdrop === 'middle' ? GLASS_CONTRAST.boundary : GLASS_CONTRAST.tinted);

    // Text on tinted glass, which shows over the wallpaper or is drawn on a card.
    const tints = [
      ['onAccentTint', theme.onAccentTint, theme.accentTint],
      ['onDestructiveTint', theme.onDestructiveTint, theme.destructiveTint],
      ['onPositiveTint', theme.onPositiveTint, theme.positiveTint],
      ['onWarningTint', theme.onWarningTint, theme.warningTint],
    ] as const;
    for (const [name, on, tint] of tints) {
      add(`${name} on its tint over wallpaper`, backdrop, on, glassOver(tint, wallpaper), GLASS_CONTRAST.text);
      add(`${name} on its tint on card`, backdrop, on, renderedOver(tint, card), GLASS_CONTRAST.text);
    }
    // Tinted glass under the pointer: its tint is told from the tint at rest, and what is
    // written on it still reads, over the wallpaper and on a card, where the tint is all it is.
    const hoveredTints = [
      ['controlTint', theme.primaryText, theme.controlTint, theme.controlTintHover],
      ['surfaceTint', theme.primaryText, theme.surfaceTint, theme.surfaceTintHover],
      ['chromeTint', theme.primaryText, theme.chromeTint, theme.chromeTintHover],
      ['accentTint', theme.onAccentTint, theme.accentTint, theme.accentTintHover],
      ['destructiveTint', theme.onDestructiveTint, theme.destructiveTint, theme.destructiveTintHover],
      ['positiveTint', theme.onPositiveTint, theme.positiveTint, theme.positiveTintHover],
      ['warningTint', theme.onWarningTint, theme.warningTint, theme.warningTintHover],
    ] as const;
    for (const [name, on, tint, hoveredTint] of hoveredTints) {
      add(`hovered ${name} against ${name} over wallpaper`, backdrop, glassOver(hoveredTint, wallpaper), glassOver(tint, wallpaper), GLASS_CONTRAST.hover);
      add(`hovered ${name} against ${name} on card`, backdrop, renderedOver(hoveredTint, card), renderedOver(tint, card), GLASS_CONTRAST.hover);
      add(`text on hovered ${name} over wallpaper`, backdrop, renderedOver(on, glassOver(hoveredTint, wallpaper)), glassOver(hoveredTint, wallpaper), GLASS_CONTRAST.text);
      add(`text on hovered ${name} on card`, backdrop, renderedOver(on, renderedOver(hoveredTint, card)), renderedOver(hoveredTint, card), GLASS_CONTRAST.text);
    }
    const accentGlass = glassOver(theme.accentTint, wallpaper);
    add('onAccentTint on accentTintRecess', backdrop, theme.onAccentTint, renderedOver(theme.accentTintRecess, accentGlass), GLASS_CONTRAST.text);
    text('secondaryText', theme.secondaryText, { accentWash: wash });
    add('accentWash against card', backdrop, wash, card, 1.05);

    // The selection pill: its label, and the label of an item that is not selected.
    for (const [name, ground] of [['track', track], ['chrome', chrome]] as const) {
      const pill = renderedOver(theme.selectionTint, ground);
      add(`selectionText on selection pill on ${name}`, backdrop, theme.selectionText, pill, GLASS_CONTRAST.label);
      if (backdrop === 'middle') {
        add(`selection pill against ${name}`, backdrop, pill, ground, theme.isLight ? GLASS_CONTRAST.tinted : GLASS_CONTRAST.boundary);
      }
    }

    if (backdrop === 'middle') {
      // Opaque fills and their on-colours do not depend on the wallpaper; boundaries are
      // judged on what it blurs to.
      add('onAccent on accent', backdrop, theme.onAccent, theme.accent, GLASS_CONTRAST.label);
      add('onDestructive on destructive', backdrop, theme.onDestructive, theme.destructive, GLASS_CONTRAST.label);
      add('onPositive on positive', backdrop, theme.onPositive, theme.positive, GLASS_CONTRAST.label);
      add('onWarning on warning', backdrop, theme.onWarning, theme.warning, GLASS_CONTRAST.label);
      // An opaque fill under the pointer: told from the fill at rest, and its on-colour still reads.
      for (const [name, on, fill, hoveredFill] of [
        ['accent', theme.onAccent, theme.accent, theme.accentHover],
        ['destructive', theme.onDestructive, theme.destructive, theme.destructiveHover],
        ['positive', theme.onPositive, theme.positive, theme.positiveHover],
        ['warning', theme.onWarning, theme.warning, theme.warningHover],
      ] as const) {
        add(`hovered ${name} fill against ${name} fill`, backdrop, hoveredFill, fill, GLASS_CONTRAST.hover);
        add(`on-colour on hovered ${name} fill`, backdrop, on, hoveredFill, GLASS_CONTRAST.label);
      }
      const rail = renderedOver(theme.railFill, card);
      // A switch that is off is found by its rail or by its knob, whichever stands out from the card.
      const knobFinds = contrast(theme.thumbFill, card) > contrast(rail, card);
      add(`switch off (${knobFinds ? 'knob' : 'rail'}) against card`, backdrop, knobFinds ? theme.thumbFill : rail, card, GLASS_CONTRAST.boundary);
      add('thumb against rail', backdrop, theme.thumbFill, rail, GLASS_CONTRAST.boundary);
      add('rail against card', backdrop, rail, card, GLASS_CONTRAST.step);
      add('accent fill against card', backdrop, theme.accent, card, GLASS_CONTRAST.boundary);
      add('accent fill against track', backdrop, theme.accent, track, GLASS_CONTRAST.boundary);
      add('platter against card', backdrop, platter, card, GLASS_CONTRAST.step);
      add('track against card', backdrop, track, card, GLASS_CONTRAST.step);
      add('control against card', backdrop, control, card, GLASS_CONTRAST.step);
      add('separator against card', backdrop, renderedOver(theme.separator, card), card, GLASS_CONTRAST.step);
      // The knob's shadow, at its densest, is its edge on a light card; a lens's lift is what
      // shows it on a dark one.
      const shadow = theme.knobShadow.slice(theme.knobShadow.indexOf('rgba'));
      if (theme.isLight) {
        add('knob shadow against card', backdrop, renderedOver(shadow, card), card, GLASS_CONTRAST.step);
      } else {
        add('lens against card', backdrop, renderedOver(theme.lensTint, card), card, GLASS_CONTRAST.step);
      }
    }
  }
  return checks;
}
