import { clamp } from 'glass_kit/src/GlassGeometry';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { mixColors, withAlpha } from 'glass_kit/src/GlassColor';
import { Component } from 'valdi_core/src/Component';
import { Rect } from '../liquid/LiquidGeometry';
import { backOf, Pose } from './WallGeometry';

export interface AcrylicSlabViewModel {
  rect: Rect;
  pose: Pose;
  /** Set on a wall that is tilted as a whole, with `pose`: the slab is then drawn flat on it. */
  onWall?: boolean;
  scale?: number;
  opacity?: number;
  zIndex?: number;
  /** How deep it is, in points. */
  thickness?: number;
  /** The light that comes out of its edge, as `#rrggbb`: the colour of what is printed on it. */
  glow: string;
  borderRadius?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
  /** What is printed on it, drawn to the size it is given. */
  print: (width: number, height: number) => void;
}

/** How deep one piece of the edge is, in points: less than shows as a step, seen from the side. */
const LAYER_DEPTH = 3;
/** The clear rim around the print. */
const RIM = 9;

/**
 * A print in a slab of clear acrylic, held at any angle. There is no solid: the face is one flat piece
 * of the engine's glass in perspective, which bends what is behind it at its rim, and the depth is the
 * outline of the face a few times over, each a little further along the way the depth is seen. The
 * outlines are light and have nothing in them, so the far edge is seen through the near face, as it is
 * in clear acrylic.
 */
export class AcrylicSlab extends Component<AcrylicSlabViewModel> {
  onRender(): void {
    const { rect, pose, onWall, scale = 1, opacity = 1, zIndex, thickness = 11, glow, borderRadius = 14, print, onTap, accessibilityLabel } =
      this.viewModel;
    const { width, height } = rect;
    const back = backOf(pose, thickness);
    const layers = Math.ceil(thickness / LAYER_DEPTH);
    const tilt = onWall ? undefined : pose;
    const light = mixColors(glow, '#ffffff', 0.3);
    // The glare is the light above: it comes over the face as that turns up or to a side.
    const glare = clamp(0.06 + (Math.abs(pose.tiltY) + Math.abs(pose.tiltX)) / 260, 0, 0.2);
    <view
      position="absolute"
      {...rect}
      zIndex={zIndex}
      scaleX={scale}
      scaleY={scale}
      opacity={opacity}
      // Seen from the side it is not where it is laid out, so that says nothing of whether it is on screen.
      ignoreParentViewport
      accessibilityLabel={accessibilityLabel}
      onTap={onTap}
    >
      <LiquidGlass
        key="face"
        {...tilt}
        position="absolute"
        left={0}
        top={0}
        width={width}
        height={height}
        borderRadius={borderRadius}
        glassMode="frosted"
        glassMaterial="crystal"
        glassBlurRadius={0}
        glassTint={withAlpha(glow, 0.1)}
        saturation={1.1}
        bevelWidth={RIM}
        innerBevelWidth={5}
        refractStrength={30}
        rimIntensity={1.5}
        edrSpecularGain={1.4}
        hasShadow
        shadowBlur={24}
        shadowOffsetY={14}
        shadowColor="rgba(0, 0, 0, 0.22)"
        touchEnabled={false}
      />
      {/* Light gets into acrylic at its face and out at its edge, which glows in the colour of the print. */}
      {Array.from({ length: layers }, (_, i) => (layers - i) / layers).forEach((depth, i) => {
        <OpticalView
          key={`edge-${i}`}
          {...tilt}
          position="absolute"
          left={back.x * depth}
          top={back.y * depth}
          width={width}
          height={height}
          borderRadius={borderRadius}
          // An outline is mixed into what fills it: a trace of its own colour, or it would be dark.
          backgroundColor={withAlpha(light, 0.01)}
          borderWidth={i === 0 ? 1.5 : LAYER_DEPTH}
          borderColor={i === 0 ? light : withAlpha(light, 0.6)}
          touchEnabled={false}
        />;
      })}
      <OpticalView
        key="print"
        {...tilt}
        position="absolute"
        left={0}
        top={0}
        width={width}
        height={height}
        borderRadius={borderRadius}
        backgroundColor="rgba(255, 255, 255, 0.01)"
        borderWidth={0.75}
        borderColor="rgba(255, 255, 255, 0.85)"
        touchEnabled={false}
      >
        <view
          position="absolute"
          left={RIM}
          top={RIM}
          width={width - RIM * 2}
          height={height - RIM * 2}
          borderRadius={Math.max(3, borderRadius - RIM)}
          slowClipping
        >
          {print(width - RIM * 2, height - RIM * 2)}
        </view>
        <OpticalView
          key="glare"
          position="absolute"
          left={1}
          top={1}
          width={width - 2}
          height={height * 0.7}
          borderRadius={borderRadius - 1}
          backgroundColor="rgba(255, 255, 255, 0.9)"
          backgroundColorEnd="rgba(255, 255, 255, 0)"
          opacity={glare}
        />
      </OpticalView>
    </view>;
  }
}
