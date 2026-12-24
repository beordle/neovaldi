import { Component } from 'valdi_core/src/Component';
import { GeometricPath, GeometricPathBuilder, GeometricPathScaleType } from 'valdi_core/src/GeometricPath';
import { GlassIconName, ICON_OUTLINES } from './GlassIconOutlines';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export type { GlassIconName } from './GlassIconOutlines';

/** The grid the icons are drawn on, and the stroke that suits it. */
const GRID = 24;
const STROKE_ON_GRID = 1.8;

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
      case 'Q':
        builder.quadTo(next(), next(), next(), next());
        break;
      case 'C':
        builder.cubicTo(next(), next(), next(), next(), next(), next());
        break;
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
  /** Fills the inside of the outline too, as the chosen tab's icon is filled. Not filled unless given. */
  fillColor?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  opacity?: number;
  /** Turns the icon about its centre, in radians. Change it inside an animation to have it turn. */
  rotation?: number;
  marginLeft?: number;
  marginRight?: number;
  marginTop?: number;
  marginBottom?: number;
}

/** A line icon from the kit's set, drawn as a vector so it is sharp at any size. */
export class GlassIcon extends Component<GlassIconViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { name, size = 20, color, fillColor, theme, ...layout } = this.viewModel;
    <shape
      {...layout}
      path={pathOf(name)}
      width={size}
      height={size}
      strokeColor={color ?? this.themeSource.resolve(theme).primaryText}
      fillColor={fillColor}
      strokeWidth={(STROKE_ON_GRID * size) / GRID}
      strokeCap="round"
      strokeJoin="round"
    />;
  }
}
