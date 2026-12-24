import { opaque, withAlpha } from 'glass_kit/src/GlassColor';
import { GlassTheme, glassThemeOf } from 'glass_kit/src/GlassTheme';
import { GALLERY_THEMES, GalleryTheme } from '../theme/themes';

/** The colours of a talk with an agent. Every one of them is the theme's, named for what it is used for here. */
export interface ChatPalette {
  theme: GlassTheme;
  /** A bar that lets nothing behind it through. */
  solid: string;
  /** The body of ground glass. */
  ground: string;
  ink: string;
  dimInk: string;
  /** What is chosen, new or going on, as text or an icon. */
  mark: string;
  /** The same as a fill: the main action, and what the person said. */
  action: string;
  onAction: string;
  /** What cannot be undone. */
  danger: string;
  onDanger: string;
  /** What is allowed with care. */
  care: string;
  onCare: string;
  /** A recess in the glass: a track, a plain button. */
  chosen: string;
}

/**
 * How much of ground glass is its own colour. Less than a panel's: its roughness leaves nothing
 * behind it to be read, so the colours there may come through.
 */
const GROUND_BODY = 0.56;

const named = (label: string): GalleryTheme => GALLERY_THEMES.find(theme => theme.shortLabel === label) ?? GALLERY_THEMES[0];

function paletteOf(dark: boolean): ChatPalette {
  const theme = glassThemeOf(named(dark ? '极光' : '晨雾').seed);
  return {
    theme,
    solid: opaque(theme.panelTint),
    ground: withAlpha(opaque(theme.panelTint), GROUND_BODY),
    ink: theme.primaryText,
    dimInk: theme.secondaryText,
    mark: theme.accentText,
    action: theme.accent,
    onAction: theme.onAccent,
    danger: theme.destructive,
    onDanger: theme.onDestructive,
    care: theme.warning,
    onCare: theme.onWarning,
    chosen: theme.platterFill,
  };
}

const DARK = paletteOf(true);
const LIGHT = paletteOf(false);

/**
 * The gallery's aurora in the dark, and its morning mist in the light. The same object every time:
 * it is handed down through every component, and a new one would have all of them render again.
 */
export const chatPalette = (dark: boolean): ChatPalette => (dark ? DARK : LIGHT);
