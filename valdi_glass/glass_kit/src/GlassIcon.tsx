import { Component } from 'valdi_core/src/Component';
import { GeometricPath, GeometricPathBuilder, GeometricPathScaleType } from 'valdi_core/src/utils/GeometricPathBuilder';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

/** The grid the icons are drawn on, and the stroke that suits it. */
const GRID = 24;
const STROKE_ON_GRID = 1.8;

/**
 * The icons, each one line drawn on a 24 by 24 grid with round caps and joins, so they share one
 * weight and one optical size. The outlines are written as path commands: `M x y` moves, `L x y`
 * draws a line, `Q cx cy x y` and `C c1x c1y c2x c2y x y` draw curves, `Z` closes, `O cx cy r`
 * adds a circle and `R x y w h r` a rounded rectangle.
 */
const ICON_OUTLINES = {
  plus: 'M12 5 L12 19 M5 12 L19 12',
  minus: 'M5 12 L19 12',
  close: 'M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5',
  check: 'M5 12.5 L10 17.5 L19 7',
  chevronDown: 'M6 9 L12 15 L18 9',
  chevronUp: 'M6 15 L12 9 L18 15',
  chevronLeft: 'M15 6 L9 12 L15 18',
  chevronRight: 'M9 6 L15 12 L9 18',
  arrowDown: 'M12 5 L12 19 M6 13 L12 19 L18 13',
  arrowUp: 'M12 19 L12 5 M6 11 L12 5 L18 11',
  arrowLeft: 'M19 12 L5 12 M11 6 L5 12 L11 18',
  swap: 'M4 8 L20 8 M16 4 L20 8 L16 12 M20 16 L4 16 M8 12 L4 16 L8 20',
  search: 'O 11 11 6.5 M15.8 15.8 L20.5 20.5',
  star: 'M12.0 3.8 L14.3 9.4 L20.4 9.9 L15.7 13.8 L17.2 19.7 L12.0 16.5 L6.8 19.7 L8.3 13.8 L3.6 9.9 L9.7 9.4 Z',
  heart: 'M12 20 C 4.5 14.5 3 10.5 3 8.5 C 3 5.7 5.2 4 7.5 4 C 9.4 4 11 5 12 6.6 C 13 5 14.6 4 16.5 4 C 18.8 4 21 5.7 21 8.5 C 21 10.5 19.5 14.5 12 20 Z',
  bolt: 'M13 3 L5 13.5 L11.5 13.5 L10.5 21 L19 10 L12.5 10 Z',
  sparkle: 'M12 3 Q 12.9 11.1 21 12 Q 12.9 12.9 12 21 Q 11.1 12.9 3 12 Q 11.1 11.1 12 3 Z',
  sun: 'O 12 12 4 M12 2.5 L12 4.5 M12 19.5 L12 21.5 M2.5 12 L4.5 12 M19.5 12 L21.5 12 M5.3 5.3 L6.7 6.7 M17.3 17.3 L18.7 18.7 M5.3 18.7 L6.7 17.3 M17.3 6.7 L18.7 5.3',
  moon: 'M20 14.5 C 18.8 15.2 17.4 15.5 16 15.5 C 11.8 15.5 8.5 12.2 8.5 8 C 8.5 6.6 8.8 5.2 9.5 4 C 6 5 3.5 8.2 3.5 12 C 3.5 16.7 7.3 20.5 12 20.5 C 15.8 20.5 19 18 20 14.5 Z',
  music: 'M10 17.5 L10 5.5 L19 4 L19 15.5 O 7.5 17.5 2.5 O 16.5 15.5 2.5',
  play: 'M8 5 L19 12 L8 19 Z',
  pause: 'M8.5 5 L8.5 19 M15.5 5 L15.5 19',
  wifi: 'M3 9.5 Q 12 1.5 21 9.5 M6.5 13 Q 12 8 17.5 13 M9.8 16.4 Q 12 14.4 14.2 16.4 O 12 19.3 0.6',
  target: 'O 12 12 8.5 O 12 12 4.5 O 12 12 0.8',
  layers: 'M12 3.5 L21 8.5 L12 13.5 L3 8.5 Z M3.5 12.5 L12 17.2 L20.5 12.5 M3.5 16 L12 20.7 L20.5 16',
  refresh: 'M19.5 12 C 19.5 16.1 16.1 19.5 12 19.5 C 7.9 19.5 4.5 16.1 4.5 12 C 4.5 7.9 7.9 4.5 12 4.5 C 14.6 4.5 16.8 5.8 18.2 7.7 M18.5 3.5 L18.5 8 L14 8',
  mail: 'R 3.5 5.5 17 13 2.5 M4 7.5 L12 13 L20 7.5',
  shield: 'M12 3 L19.5 6 L19.5 11.5 C 19.5 16 16.5 19.3 12 21 C 7.5 19.3 4.5 16 4.5 11.5 L4.5 6 Z',
  contrast: 'O 12 12 8.5 M12 3.5 L12 20.5',
  smile: 'O 12 12 8.5 M8.5 14 Q 12 17.5 15.5 14 O 9 9.8 0.5 O 15 9.8 0.5',
  thumbsUp: 'M8 10.5 L8 20 M8 10.5 L12 3.5 C 13.6 3.5 14.5 4.8 14.2 6.3 L13.5 9.5 L18.5 9.5 C 19.8 9.5 20.7 10.7 20.4 12 L19 18.3 C 18.8 19.3 17.9 20 16.9 20 L4.5 20 L4.5 10.5 L8 10.5',
  flame: 'M12 21 C 7.9 21 5.5 18.3 5.5 14.8 C 5.5 11.5 8 9.6 9.3 7.3 C 10.1 5.9 10.3 4.5 10 3 C 13.5 4.6 15 7.6 14.6 10.3 C 15.6 9.8 16.2 8.9 16.4 8 C 17.8 9.7 18.5 12 18.5 14.5 C 18.5 18.2 16 21 12 21 Z',
  record: 'O 12 12 8.5 O 12 12 3.5',
  grid: 'R 4.5 4.5 6 6 1.5 R 13.5 4.5 6 6 1.5 R 4.5 13.5 6 6 1.5 R 13.5 13.5 6 6 1.5',
  list: 'M4.5 6.5 L5.5 6.5 M9 6.5 L19.5 6.5 M4.5 12 L5.5 12 M9 12 L19.5 12 M4.5 17.5 L5.5 17.5 M9 17.5 L19.5 17.5',
};

export type GlassIconName = keyof typeof ICON_OUTLINES;

function buildPath(outline: string): GeometricPath {
  const builder = new GeometricPathBuilder(GRID, GRID, GeometricPathScaleType.Contain);
  // `M12` is a command with its first number attached.
  const tokens = outline.replace(/([MLQCZOR])(?=[\d.-])/g, '$1 ').split(' ').filter(token => token.length > 0);
  let index = 0;
  const next = (): number => Number(tokens[index++]);
  while (index < tokens.length) {
    switch (tokens[index++]) {
      case 'M':
        builder.moveTo(next(), next());
        break;
      case 'L':
        builder.lineTo(next(), next());
        break;
      case 'Q': {
        const controlX = next();
        const controlY = next();
        builder.quadTo(next(), next(), controlX, controlY);
        break;
      }
      case 'C': {
        const control1X = next();
        const control1Y = next();
        const control2X = next();
        const control2Y = next();
        builder.cubicTo(next(), next(), control1X, control1Y, control2X, control2Y);
        break;
      }
      case 'Z':
        builder.close();
        break;
      case 'O': {
        const centerX = next();
        const centerY = next();
        const radius = next();
        builder.ovalTo(centerX - radius, centerY - radius, radius * 2, radius * 2);
        break;
      }
      case 'R': {
        const x = next();
        const y = next();
        const width = next();
        const height = next();
        const radius = next();
        builder.roundRectTo(x, y, width, height, radius, radius);
        break;
      }
    }
  }
  return builder.build();
}

const builtPaths = new Map<GlassIconName, GeometricPath>();

function pathOf(name: GlassIconName): GeometricPath {
  let path = builtPaths.get(name);
  if (path === undefined) {
    path = buildPath(ICON_OUTLINES[name]);
    builtPaths.set(name, path);
  }
  return path;
}

export interface GlassIconViewModel {
  name: GlassIconName;
  /** The side of the square the icon is drawn in. Defaults to 20. */
  size?: number;
  /** Defaults to the primary text colour of the surrounding theme. */
  color?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  opacity?: number;
  marginLeft?: number;
  marginRight?: number;
  marginTop?: number;
  marginBottom?: number;
}

/** A line icon from the kit's set, drawn as a vector so it is sharp at any size. */
export class GlassIcon extends Component<GlassIconViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { name, size = 20, color, theme, ...layout } = this.viewModel;
    <shape
      {...layout}
      path={pathOf(name)}
      width={size}
      height={size}
      strokeColor={color ?? this.themeSource.resolve(theme).primaryText}
      strokeWidth={(STROKE_ON_GRID * size) / GRID}
      strokeCap="round"
      strokeJoin="round"
    />;
  }
}
