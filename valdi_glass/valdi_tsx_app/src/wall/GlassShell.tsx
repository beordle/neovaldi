import { clamp } from 'glass_kit/src/GlassGeometry';
import { mixColors, withAlpha } from 'glass_kit/src/GlassColor';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { Rect } from '../liquid/LiquidGeometry';
import { FLAT, Pose } from './WallGeometry';

export interface GlassShellViewModel {
  rect: Rect;
  /** How it is held. Left out on a wall that is tilted as a whole: it lies flat on it. */
  pose?: Pose;
  scale?: number;
  /** How far it has come off the wall, from 0 to 1: what is up casts a wider shadow. */
  lift?: number;
  /** The light it throws around itself as it comes off the wall, as `#rrggbb`. */
  glow?: string;
  zIndex?: number;
  borderRadius?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
  /** What is in it, drawn to the size it is given. */
  content: (width: number, height: number) => void;
}

const SHADE = '#000000';
/** The glass that shows around what is in the shell. */
export const SHELL_RIM = 7;

/**
 * Something opaque in a shell of clear glass: its rim bends what is behind it, and light slides over
 * the whole of it as it turns. It is one plane, so it may be held at any angle.
 */
export class GlassShell extends Component<GlassShellViewModel> {
  onRender(): void {
    const { rect, pose = FLAT, scale = 1, lift = 0, glow = SHADE, zIndex, borderRadius = 18, content, onTap, accessibilityLabel } = this.viewModel;
    const width = rect.width - SHELL_RIM * 2;
    const height = rect.height - SHELL_RIM * 2;
    <view
      position="absolute"
      {...rect}
      zIndex={zIndex}
      scaleX={scale}
      scaleY={scale}
      // On a tilted wall it is not seen where it is laid out, so that says nothing of whether it is on screen.
      ignoreParentViewport
      accessibilityLabel={accessibilityLabel}
      onTap={onTap}
    >
      <LiquidGlass
        {...pose}
        width={rect.width}
        height={rect.height}
        borderRadius={borderRadius}
        glassMode="frosted"
        glassRigid
        glassMaterial="crystal"
        glassBlurRadius={0}
        glassTint="rgba(255, 255, 255, 0.05)"
        bevelWidth={SHELL_RIM + 2}
        refractStrength={26}
        rimIntensity={1.7}
        hasShadow
        shadowBlur={16 + lift * 44}
        shadowOffsetY={8 + lift * 6}
        shadowColor={withAlpha(mixColors(SHADE, glow, lift), 0.4 + lift * 0.3)}
        touchEnabled={false}
      >
        <view position="absolute" left={SHELL_RIM} top={SHELL_RIM} width={width} height={height} borderRadius={borderRadius - SHELL_RIM} slowClipping>
          {content(width, height)}
          {/* A streak of light over the glass, which slides across as it turns. */}
          <OpticalView
            key="glare"
            position="absolute"
            left={-width * 0.35}
            top={-height * 0.3}
            width={width * 0.62}
            height={height * 1.6}
            rotation={0.42}
            translationX={pose.tiltY * width * 0.022}
            translationY={pose.tiltX * height * 0.01}
            backgroundColor="rgba(255, 255, 255, 0.9)"
            backgroundColorEnd="rgba(255, 255, 255, 0)"
            opacity={clamp(0.07 + lift * 0.05 + (Math.abs(pose.tiltX) + Math.abs(pose.tiltY)) / 220, 0, 0.24)}
          />
        </view>
      </LiquidGlass>
    </view>;
  }
}
