import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';

export interface WallBackdropViewModel {
  width: number;
  height: number;
}

const DISCS = [
  { x: 0.2, y: 0.24, size: 0.78, from: 'rgba(255, 205, 120, 0.85)', to: 'rgba(255, 92, 120, 0.1)', angle: 60 },
  { x: 0.86, y: 0.5, size: 0.92, from: 'rgba(90, 225, 255, 0.75)', to: 'rgba(80, 90, 255, 0.05)', angle: 200 },
  { x: 0.26, y: 0.86, size: 0.86, from: 'rgba(255, 120, 215, 0.7)', to: 'rgba(120, 70, 255, 0.05)', angle: 330 },
];
const RINGS = 9;

/** What stands behind clear acrylic: shapes with edges, since bent light shows only where there is something to bend. */
export class WallBackdrop extends Component<WallBackdropViewModel> {
  onRender(): void {
    const { width, height } = this.viewModel;
    DISCS.forEach(({ x, y, size, from, to, angle }, i) => {
      const side = width * size;
      <OpticalView
        key={`disc-${i}`}
        compositorLayer="background"
        position="absolute"
        left={width * x - side / 2}
        top={height * y - side / 2}
        width={side}
        height={side}
        borderRadius={side / 2}
        backgroundColor={from}
        backgroundColorEnd={to}
        gradAngle={angle}
        touchEnabled={false}
      />;
    });
    for (let i = 1; i <= RINGS; i++) {
      const side = i * 92;
      <OpticalView
        key={`ring-${i}`}
        compositorLayer="background"
        position="absolute"
        left={width * 0.62 - side / 2}
        top={height * 0.42 - side / 2}
        width={side}
        height={side}
        borderRadius={side / 2}
        backgroundColor="rgba(255, 255, 255, 0.01)"
        borderWidth={1.5}
        borderColor="rgba(255, 255, 255, 0.6)"
        touchEnabled={false}
      />;
    }
  }
}
