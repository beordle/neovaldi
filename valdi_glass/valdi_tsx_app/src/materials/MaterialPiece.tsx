import { Material, MaterialViewModel } from 'glass_kit/src/GlassEffects.generated';
import { Component } from 'valdi_core/src/Component';
import { Point } from '../liquid/LiquidGeometry';
import { ROOM } from './MaterialGeometry';

export interface MaterialPieceViewModel extends Pick<MaterialViewModel, 'kind' | 'color' | 'radius' | 'edge' | 'lift' | 'pressed' | 'marked' | 'image'> {
  /** From the left and top of what it lies on; its shadow falls outside of this. */
  left?: number;
  top?: number;
  width: number;
  height: number;
  /** See `lampAt`. */
  lamp: Point;
  /** Where a finger is, and where it came from, from the middle of the piece. */
  to?: Point;
  from?: Point;
  stitched?: boolean;
  /** Drawn so many times as large as `radius`, `edge` and `lift` were chosen for; 1 unless given. */
  scale?: number;
}

const MIDDLE: Point = { x: 0, y: 0 };

/** One piece of a material. It takes no touches: what it is part of does. */
export class MaterialPiece extends Component<MaterialPieceViewModel> {
  onRender(): void {
    const { left = 0, top = 0, width, height, lamp, to = MIDDLE, from = to, stitched, scale = 1, radius = 0, edge = 1, lift = 0, ...piece } = this.viewModel;
    const room = ROOM * scale;
    <Material
      {...piece}
      position="absolute"
      left={left - room}
      top={top - room}
      width={width + room * 2}
      height={height + room * 2}
      room={room}
      radius={radius * scale}
      edge={edge * scale}
      lift={lift * scale}
      lightX={lamp.x}
      lightY={lamp.y}
      toX={to.x}
      toY={to.y}
      fromX={from.x}
      fromY={from.y}
      stitched={stitched ? 1 : 0}
      touchEnabled={false}
    />;
  }
}
