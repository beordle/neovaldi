import { View } from 'valdi_tsx/src/NativeTemplateElements';

/**
 * Typed attribute contracts for the optical layer classes registered by the glass rendering
 * backend. These are the only place the attribute names are spelled out on the TypeScript side;
 * `<custom-view>` itself accepts any attribute, so a typo there fails silently at runtime.
 */

/** Which of the compositor's three physical layers an element is routed to. */
export type CompositorLayer = 'background' | 'content' | 'overlay';

/** Named material tiers understood by the backend's `glassMaterial` attribute. */
export type GlassMaterial = 'liquid' | 'crystal' | 'opal' | 'acrylic' | 'vinyl';

/** Wallpaper presets understood by the mesh gradient layer. */
export type MeshPreset = 'aurora' | 'midnight' | 'mist';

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
  /** Settling time, in seconds, of spring-animated attribute changes on this element. */
  springDuration?: number;
  /** Overshoot of spring-animated attribute changes, 0 (none) to 1. */
  springBounce?: number;
  clipToBounds?: boolean;
}

/** Refraction, blur and highlight parameters of a liquid glass surface. */
export interface LiquidGlassOptics {
  /** Backdrop blur, as a level of the shared blur pyramid (0 is sharp). */
  glassBlurRadius?: number;
  glassTint?: string;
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

export interface JfaGlassViewModel extends LiquidGlassViewModel {
  /** Index of the built-in silhouette the distance field is generated from. */
  jfaShapeKind?: number;
}

export interface VariableBlurViewModel extends OpticalViewModel {
  /** Blur pyramid level reached at the far edge of the gradient. */
  varBlurMaxLod?: number;
}

export interface MeshGradientViewModel extends OpticalViewModel {
  meshPreset?: MeshPreset;
  /** Animation phase of the gradient, in seconds. */
  meshTime?: number;
}
