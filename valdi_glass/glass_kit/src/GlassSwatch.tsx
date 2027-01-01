import { Component } from 'valdi_core/src/Component';
import { withAlpha } from './GlassColor';
import { pillRadius } from './GlassMetrics';
import { GlassTheme } from './GlassTheme';

const CHECKER_LIGHT = '#FFFFFF';
const CHECKER_DARK = '#C9CCD3';

export interface GlassCheckerViewModel {
  width: number;
  height: number;
  borderRadius: number;
}

/** Two rows of squares behind a colour that is not opaque. */
export class GlassChecker extends Component<GlassCheckerViewModel> {
  onRender(): void {
    const { width, height, borderRadius } = this.viewModel;
    const side = height / 2;
    const columns = Math.ceil(width / side);
    <view
      position="absolute"
      left={0}
      top={0}
      width={width}
      height={height}
      borderRadius={borderRadius}
      backgroundColor={CHECKER_LIGHT}
      slowClipping={true}
    >
      {Array.from({ length: columns }, (_, column) => column).forEach(column => {
        <view
          key={`${column}`}
          position="absolute"
          left={column * side}
          top={column % 2 === 0 ? 0 : side}
          width={side}
          height={side}
          backgroundColor={CHECKER_DARK}
        />;
      })}
    </view>;
  }
}

export interface GlassSwatchViewModel {
  /** `#RRGGBB`. */
  color: string;
  /** From 0 to 1. Defaults to 1. */
  opacity?: number;
  size: number;
  /** Defaults to a circle. */
  borderRadius?: number;
  theme: GlassTheme;
}

/** A colour shown for what it is, over a checkerboard where it is not opaque. */
export class GlassSwatch extends Component<GlassSwatchViewModel> {
  onRender(): void {
    const { color, size, theme } = this.viewModel;
    const opacity = this.viewModel.opacity ?? 1;
    const borderRadius = this.viewModel.borderRadius ?? pillRadius(size);
    <view width={size} height={size}>
      {opacity < 1 ? <GlassChecker width={size} height={size} borderRadius={borderRadius} /> : undefined}
      <view
        key="color"
        position="absolute"
        left={0}
        top={0}
        width={size}
        height={size}
        borderRadius={borderRadius}
        backgroundColor={withAlpha(color, opacity)}
        borderWidth={1}
        borderColor={theme.separator}
      />
    </view>;
  }
}
