import { View } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial, GlassMode } from './GlassAbi.generated';

// The values of `glassMaterial` and `glassMode` are those of the scene ABI.
export type { GlassMaterial, GlassMode } from './GlassAbi.generated';

/**
 * Typed attribute contracts for the optical layer classes registered by the glass rendering
 * backend. These are the only place the attribute names are spelled out on the TypeScript side;
 * `<custom-view>` itself accepts any attribute, so a typo there fails silently at runtime.
 */

/** Which of the compositor's three physical layers an element is routed to. */
export type CompositorLayer = 'background' | 'content' | 'overlay';

/** Attributes every optical layer accepts in addition to the regular view attributes. */
export interface OpticalAttributes {
  /** Superellipse exponent of the rounded corners. */
  squircleN?: number;
  /** Second color of a two-stop background gradient. */
  backgroundColorEnd?: string;
  /** Gradient angle in degrees. */
  gradAngle?: number;
  /** Draws the animated focus glow around the element. */
  aiAura?: boolean;
  hasShadow?: boolean;
  shadowBlur?: number;
  shadowOffsetY?: number;
  shadowColor?: string;
  compositorLayer?: CompositorLayer;
  clipToBounds?: boolean;
}

/** Refraction, blur and highlight parameters of a liquid glass surface. */
export interface LiquidGlassOptics {
  /** Backdrop blur, as a level of the shared blur pyramid (0 is sharp). */
  glassBlurRadius?: number;
  /**
   * Whether the surface is frosted glass or a clear lens, which shows the backdrop sharp and
   * slightly magnified. A lens inside another glass still shows the backdrop; frosted glass
   * there is reduced to its tint. Set it on any surface whose blur is small or changes: a
   * surface that leaves it out is a lens while its blur is below 0.45, as it was before this
   * attribute existed.
   */
  glassMode?: GlassMode;
  glassTint?: string;
  /**
   * How rough the face is, 0 (polished) to 1: ground glass scatters what is behind it until only
   * its colors are left, and shows a fine grain. For glass that text is read on.
   */
  glassRoughness?: number;
  /**
   * Leaves the edge bare: the body of the glass, its tint, blur and roughness, comes in over this
   * many points from it, at most the bevel's width. 0 has the body reach the edge.
   */
  glassBodyInset?: number;
  bevelWidth?: number;
  innerBevelWidth?: number;
  refractStrength?: number;
  rimIntensity?: number;
  /** Gain of specular highlights above SDR white. */
  edrSpecularGain?: number;
  saturation?: number;
  vibrancyLift?: number;
  innerShadowStrength?: number;
  outerStrokeAlpha?: number;
  /** Surfaces sharing a non-zero group id fuse into one droplet when they come close. */
  mergeGroup?: number;
  glassMaterial?: GlassMaterial;
  /** Raw material bit field. Prefer `glassMaterial`; this exists for values it cannot name. */
  materialFlags?: number;
  /** Velocity in points per second, used to stretch the surface along its motion. */
  velX?: number;
  velY?: number;
}

/** View attributes a kit surface forwards to its backing layer. */
export type SurfaceViewAttributes = Omit<View, 'ref' | 'key'>;

export interface OpticalViewModel extends SurfaceViewAttributes, OpticalAttributes {}

export interface LiquidGlassViewModel extends OpticalViewModel, LiquidGlassOptics {}

/**
 * The silhouettes the engine draws itself, each by the number the scene ABI gives it
 * (`JfaShapeKind` in `abi/scene_abi.json`). The ABI's 0 is a mask of the glyph atlas, which the
 * engine makes for its own text and no attribute can supply, so it has no name here.
 */
export const GLASS_JFA_SHAPES = { star: 1, heart: 2 } as const;

/** A value of the `jfaShapeKind` attribute: one of `GLASS_JFA_SHAPES`. */
export type GlassJfaShapeKind = (typeof GLASS_JFA_SHAPES)[keyof typeof GLASS_JFA_SHAPES];

export interface JfaGlassViewModel extends LiquidGlassViewModel {
  /** The built-in silhouette the distance field is generated from: `GLASS_JFA_SHAPES.star` unless given. */
  jfaShapeKind?: GlassJfaShapeKind;
}

export interface VariableBlurViewModel extends OpticalViewModel {
  /** Blur pyramid level reached at the far edge of the gradient. */
  varBlurMaxLod?: number;
}

export interface MeshGradientViewModel extends OpticalViewModel {
  /** The nine control colours of the gradient, row by row from the top left, each a 0xRRGGBB number. */
  meshColors?: readonly number[];
  /** Animation phase of the gradient, in seconds. */
  meshTime?: number;
}
