import { ImageView, View } from 'valdi_tsx/src/NativeTemplateElements';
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

/** The ways of `blendMode`. */
export type BlendMode =
  | 'normal' | 'multiply' | 'screen' | 'overlay' | 'darken' | 'lighten' | 'colorDodge' | 'colorBurn' | 'softLight'
  | 'hardLight' | 'difference' | 'exclusion' | 'hue' | 'saturation' | 'color' | 'luminosity' | 'sourceAtop'
  | 'destinationOver' | 'destinationOut' | 'destinationIn' | 'plusDarker' | 'plusLighter';

/** Attributes every optical layer accepts in addition to the regular view attributes. */
export interface OpticalAttributes {
  /** Superellipse exponent of the rounded corners. */
  squircleN?: number;
  /** Second color of a two-stop background gradient. */
  backgroundColorEnd?: string;
  /** Gradient angle in degrees. */
  gradAngle?: number;
  hasShadow?: boolean;
  shadowBlur?: number;
  shadowOffsetY?: number;
  shadowColor?: string;
  compositorLayer?: CompositorLayer;
  clipToBounds?: boolean;
  /**
   * Has `onHoverChange` called for every move of the pointer over the element as well, with `hovered` true and where
   * the pointer is now. For an element whose parts are no elements of their own, like the slices of a ring. Render only when
   * what the place means has changed: a pointer moves many times a second.
   */
  hoverMoves?: boolean;
  /**
   * Turns the element, with everything in it, out of the screen about its middle and shows it in
   * perspective, in degrees up to 80: `tiltX` has the top go away, `tiltY` the right side. A touch
   * finds what it sees. A tilt inside a tilted element does nothing. Glass keeps bending what is
   * behind it, where it is seen. Animated like any number.
   */
  tiltX?: number;
  tiltY?: number;
  /**
   * Draws the element and what is in it out of focus, each point spread this many points. The
   * glasses in it stay sharp.
   */
  contentBlur?: number;
  /**
   * How the element, with what is in it, is put on what is drawn before it, up to the nearest element that is
   * `isolated`. `destinationIn` is a mask: the last child of an isolated element, it leaves of the others only what
   * it covers. An element with a blend mode, a color matrix or `isolated` is drawn as one picture, and a
   * glass in it is just its tint.
   */
  blendMode?: BlendMode;
  isolated?: boolean;
  /**
   * Other colors for the element and what is in it: four rows, of what red, green, blue and alpha become, each of
   * how much of r, g, b and a goes into it and one more to add. Colors are 0 to 1, as a display is sent them.
   */
  colorMatrix?: readonly number[];
  /** CoreUI CUIInnerShadow-style analytical SDF inner shadow along the upper-left inset rim. */
  innerShadow?: boolean;
  /** CoreUI CUIInnerGlow-style analytical SDF inner glow tinted by borderColor. */
  innerGlow?: boolean;
  /** CoreUI CUIOuterGlow-style Gaussian outer glow emitted behind the surface (uses borderColor / default cool white). */
  outerGlow?: boolean;
  /** CoreUI CUIOuterBevelEmboss-style raised micro-bevel emboss (upper-left highlight, lower-right bevel). */
  bevelEmboss?: boolean;
  /** CoreUI CUISmoothEmboss-style wide pillowy S-curve relief emboss. */
  smoothEmboss?: boolean;
  /** CoreUI CUIInnerBevelEmboss-style recessed stamped/engraved bevel (inverted lighting + multiply depth). */
  innerBevelEmboss?: boolean;
  /** CoreUI CUIEmbossColorize-style hue-tinted highlight & saturated shadow colorization for emboss shading. */
  embossColorize?: boolean;
  /** Anisotropic brushed titanium / satin sheen coupled to pointer/gyroscope angle. */
  brushedMetal?: boolean;
  /** Angular OKLab conic gradient cycling backgroundColor -> backgroundColorEnd -> borderColor around the center. */
  conicGradient?: boolean;
  /** CoreImage lenticularHalo/starshine-style chromatic lens flare and 6-ray starshine. */
  lensFlare?: boolean;
  /** CoreImage spotLight/vignetteeffect-style focused spotlight with velvet edge vignette. */
  spotVignette?: boolean;
  /** NanoUniverse calliope_atmosphere-style Rayleigh blue-to-amber planetary limb glow. */
  atmosphereGlow?: boolean;
  /** QuartzCore alpha_smooth_threshold / CoreImage disintegrate organic dissolve progress, 0 (solid) to 1 (animatable). */
  dissolve?: number;
  /** CoreImage pageCurl / accordionFold physical paper fold shading. */
  pageFold?: 'none' | 'curl' | 'accordion';
  /** Material / Fluid touch ripple progress (0..1, animatable) radiating from pointer_uv with edge conduction. */
  tapRipple?: number;
  /** CoreImage sunbeams-style warm volumetric radial rays rotating with phase/pointer. */
  sunbeams?: boolean;
  /** Thin-film optical interference pearlescent/holographic titanium foil coupled to pointer/gyroscope angle. */
  iridescentFoil?: boolean;
  /** 2x2 twill woven carbon fiber with dual-axis orthogonal anisotropic specular sheen. */
  carbonWeave?: boolean;
  /** Dual-layer refractive underwater caustic light network with subtle RGB dispersion. */
  causticWater?: boolean;
  /** 35mm cinema luminance-weighted film grain with warm highlight halation and subtle vignette. */
  filmHalation?: boolean;
  /** 3-layer domain-warped silk aurora curtain interpolated in perceptually uniform OKLab color space. */
  auroraSilk?: boolean;
  /** Trinitron CRT aperture-grille RGB phosphor triad mask, horizontal scanlines, and soft tube vignette. */
  crtScanline?: boolean;
  /** CoreImage dotScreen / CMYK halftone 45-degree anti-aliased print dot matrix modulated by luminance. */
  halftoneDots?: boolean;
  /** Charlie-sheen grazing-angle microfiber velvet/suede shading with pointer-coupled directional nap. */
  velvetSuede?: boolean;
  /** Procedural studio-softbox chrome / liquid mercury environment reflection with flowing normal ripples. */
  liquidMercury?: boolean;
  /** Dual-layer pointer-parallax cosmic starfield with color-temperature stars and soft nebula clouds. */
  starfieldNebula?: boolean;
  /** Walnut/oak organic domain-warped growth rings with vessel pores and satin varnish sheen. */
  woodGrain?: boolean;
  /** Carrara / Nero Marquina multi-octave domain-warped mineral marble veins with polished sheen. */
  marbleVein?: boolean;
  /** Luxury watch-dial rose-engine lathe guilloche engraving with metallic glint. */
  guilloche?: boolean;
  /** Anisotropic hairline brushed rose-copper with subtle verdigris rim patina. */
  brushedCopper?: boolean;
  /** Mother-of-pearl / abalone nacre organic opalescent luster. */
  pearlescentShell?: boolean;
  /** Topographic elevation map with crisp anti-aliased major and minor contour lines. */
  topoContour?: boolean;
  /** Pebbled calfskin leather Voronoi bump normal field with matte pore sheen. */
  leatherGrain?: boolean;
  /** Faceted Voronoi prism crystal with pointer-coupled diamond spectral fire. */
  prismCrystal?: boolean;
  /** Terrazzo stone aggregate with multi-color mineral chips in matte cement. */
  terrazzo?: boolean;
  /** Song Dynasty celadon ceramic glaze with fine ice-crackle crazing and translucent rim pool. */
  ceramicGlaze?: boolean;
  /** Damascus folded forged steel with high-frequency wavy steel bands and anisotropic sheen. */
  damascusSteel?: boolean;
  /** Hand-hammered silver/brass Voronoi dimple normal field with warm metallic specular. */
  hammeredMetal?: boolean;
  /** Handmade Japanese washi / cotton rag paper with organic long kozo fibers. */
  washiPaper?: boolean;
  /** Woven linen / denim fabric with irregular warp-and-weft slub threads. */
  linenFabric?: boolean;
  /** Organic domain-warped dark liquid oil slick / soap-bubble thin-film interference. */
  oilSlick?: boolean;
  /** Discrete pointer-coupled metallic micro-crystal sparkle glitter flakes. */
  sparkleGlitter?: boolean;
  /** Multi-layer large-aperture out-of-focus luminous bokeh light discs. */
  bokehLights?: boolean;
  /** Volcanic cooled basalt crust with pulsing incandescent lava magma fissures. */
  lavaMagma?: boolean;
  /** Gothic stained glass with Voronoi translucent jewel panes and dark lead cames. */
  stainedGlass?: boolean;
  /** Multi-harmonic Siri-style glowing acoustic equalizer wave ribbons. */
  equalizerWave?: boolean;
  /** Precision gold-plated PCB circuit board with 45-degree copper traces, vias, and signal pulses. */
  circuitBoard?: boolean;
  /** Precision machined hexagonal acoustic honeycomb recess grid. */
  honeycombGrid?: boolean;
  /** Tactical sonar / radar concentric range rings with rotating phosphor sweep and target blips. */
  sonarRadar?: boolean;
  /** Engineering blueprint coordinate grid with major/minor drafting lines. */
  blueprintGrid?: boolean;
  /** Cyberpunk RGB horizontal chromatic shear and animated scanline tear bands (stackable overlay). */
  glitchChroma?: boolean;
  /** Kintsugi gilded metallic gold-leaf Voronoi crack veins with specular sheen (stackable overlay). */
  goldLeaf?: boolean;
  /** Hardware GPU CoreImage-style filter applied to image and external video/camera textures. */
  imageFilter?: 'none' | 'noir' | 'sepia' | 'duotone' | 'thermal' | 'halftone' | 'pixelate' | 'posterize' | 'crt';
  /** Soft cinematic radial vignette applied to image and external textures. */
  imageVignette?: boolean;
  /** RGB horizontal chromatic aberration dispersion applied to image and external textures. */
  imageChroma?: boolean;
  /** 35mm luminance-weighted silver-halide film grain applied to image and external textures. */
  imageGrain?: boolean;
  /** 35mm warm red-amber highlight halation glow with Kodak shadow toe for images and video. */
  imageHalation?: boolean;
  /** 5-tap cross soft portrait/highlight bloom halo for images and video. */
  imageBloom?: boolean;
  /** 5-tap Unsharp Mask edge sharpening for images and video. */
  imageSharpen?: boolean;
  /** Cyberpunk horizontal scanline slice RGB shear and digital glitch tear for images and video. */
  imageGlitch?: boolean;
  /** Apple Intelligence-style perimeter light ribbon with organic wave modulation. */
  edgeLight?: boolean;
  /** Animation phase in radians for `edgeLight` (animatable). */
  edgeLightPhase?: number;
}

/** Refraction, blur and highlight parameters of a liquid glass surface. */
export interface LiquidGlassOptics {
  /**
   * Backdrop blur, as a level of the shared blur pyramid: 0 is sharp, 4 the widest. A frame with
   * a glass past 3 has one more level made for it.
   */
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
  /**
   * How round the neck between the surfaces of a group is, in points: they begin to reach for each
   * other when they are this near, and touch at 0.586 of it. The same for all of a group.
   */
  mergeRadius?: number;
  glassMaterial?: GlassMaterial;
  /** Raw material bit field. Prefer `glassMaterial`; this exists for values it cannot name. */
  materialFlags?: number;
  /** Velocity in points per second, used to stretch the surface along its motion. */
  velX?: number;
  velY?: number;
  /**
   * Glass is a drop: it stretches a little along its way as it moves. This one keeps its shape, as
   * glass has to that lies on something solid or frames it, which would come out from under it.
   */
  glassRigid?: boolean;
  /** QuartzCore no-bleed mode: clamps refraction inside bounds and disables outer edge bleed. */
  glassNoBleed?: boolean;
  /** QuartzCore conic_shading mode: angular dual-lobe prismatic rim sweep coupled to pointer/gyroscope. */
  glassConicSpecular?: boolean;
  /** CoreImage motionBlur-style velocity-coupled directional backdrop blur along (velX, velY). */
  glassMotionBlur?: boolean;
  /** CoreImage rippleTransition-style pointer-centered refractive wave progress, 0 (off) to 1 (animatable). */
  glassRipple?: number;
  /** CoreImage filmic Bloom highlight halo over the shared backdrop pyramid. */
  glassBloom?: boolean;
  /** CoreImage filmic Gloom soft dark veil over the shared backdrop pyramid. */
  glassGloom?: boolean;
  /** CoreImage PhotoEffectNoir high-contrast silver-gelatin monochrome cinema film over the backdrop. */
  glassNoir?: boolean;
  /** CoreImage local optical distortion over the backdrop: convex bump, inward pinch, or vortex twirl. */
  glassDistort?: 'none' | 'bump' | 'pinch' | 'twirl';
  /** CoreImage privacy/artistic mosaic over the backdrop: hexagonal pixellate, Voronoi crystallize, or 6-fold kaleidoscope. */
  glassMosaic?: 'none' | 'hex' | 'crystal' | 'kaleidoscope';
  /** CoreImage zoomBlur-style 5-tap radial zoom blur radiating from the glass center. */
  glassZoomBlur?: boolean;
  /** QuartzCore chromatic_aberration_map-style prismatic RGB spectral rim dispersion along the glass bevel. */
  glassChromaticRim?: boolean;
  /** Architectural reeded/fluted cylindrical lens glass with horizontal periodic refraction and ridge highlight. */
  glassFluted?: boolean;
  /** CoreImage falseColor / FLIR thermal infrared ironbow colormap with isotherm contour over the backdrop. */
  glassThermal?: boolean;
}

/** View attributes a kit surface forwards to its backing layer. */
export type SurfaceViewAttributes = Omit<View, 'ref' | 'key'>;

export interface OpticalViewModel extends SurfaceViewAttributes, OpticalAttributes {}

/** Image attributes combined with hardware GPU CoreImage-style optical filters (`imageFilter`, `imageHalation`, `imageBloom`, `imageSharpen`, `imageGlitch`, etc.). */
export interface OpticalImageViewModel extends Omit<ImageView, 'ref' | 'key'>, OpticalAttributes {}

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
  /** Blur pyramid level reached at the far edge of the gradient. Animated like any number. */
  varBlurMaxLod?: number;
  /** Normalized start X (0..1) where blur reaches `varBlurMaxLod`. */
  varBlurGradX0?: number;
  /** Normalized start Y (0..1) where blur reaches `varBlurMaxLod`. */
  varBlurGradY0?: number;
  /** Normalized end X (0..1) where blur tapers to 0. */
  varBlurGradX1?: number;
  /** Normalized end Y (0..1) where blur tapers to 0. */
  varBlurGradY1?: number;
  /** Progressive tint modulated by the variable blur mask. */
  glassTint?: string;
}

/**
 * A beam of light that starts in the middle of the element and goes through the glasses drawn before
 * it: it bends, is reflected, stays inside where it is too oblique to get out, and follows the necks
 * between glasses that have fused. Lengths are in points, angles in degrees.
 */
export interface LightBeamViewModel extends OpticalViewModel {
  lightColor?: string;
  /** How bright the whole beam is, shared among its rays. */
  lightPower?: number;
  /** Where it goes: 0 to the right, 90 down. */
  lightAngle?: number;
  /** How wide it starts. */
  lightAperture?: number;
  /** The angle between its outermost rays. */
  lightSpread?: number;
  /** How wide one ray is drawn, to where it has faded to 1/e². */
  lightWaist?: number;
  lightRays?: number;
  /** How many wavelengths it is made of; 1 is a laser, which glass does not fan out. */
  lightBands?: number;
  /** The refractive index of the glass, 1.5 unless given. */
  lightIndex?: number;
  /** How much the index differs from one wavelength to another: Cauchy's B, in µm². Flint glass has 0.013. */
  lightDispersion?: number;
  /** What the glass keeps of it over 100 points, as the exponent of Beer and Lambert's law. */
  lightAbsorption?: number;
  /** How far the light has come, as an optical path: a point of glass counts for as many as its index. */
  lightReach?: number;
  /** The length of a pulse that ends where the light has come to; 0 for a beam lit all the way. */
  lightLength?: number;
  /** Over what distance the beam widens by √2; 0 for one that does not. */
  lightRayleigh?: number;
  /** How much the light hides of what is behind it: 0 adds to it, which cannot be seen on white. */
  lightCover?: number;
  /** The light of a hot body, in kelvin, tinted by `lightColor`. */
  lightTemperature?: number;
  /** For how many seconds that body has been cooling. */
  lightAge?: number;
  /** Whether glass is in its way at all, which it is unless this is false. */
  lightThroughGlass?: boolean;
}

/**
 * Northern lights over the whole element, on whatever is behind it, which is best dark: rays of the
 * lines oxygen and nitrogen shine in, each at the height it does. They stand still while
 * `auroraTime` does, and cost nothing then.
 */
export interface AuroraViewModel extends OpticalViewModel {
  /** In seconds; animate it linearly for the curtain to drift. */
  auroraTime?: number;
  /** 0 is a dark sky, 1 a storm, which reaches lower and has a violet hem. */
  auroraEnergy?: number;
  /** Where the field is disturbed, in points from the element's top left. */
  auroraTouchX?: number;
  auroraTouchY?: number;
  /** How much it is, 0 to 1: the rays are drawn there and grow brighter. */
  auroraPull?: number;
}

/**
 * What the layer of an effect package takes besides its parameters, which are the attributes
 * `effectParam0` to `effectParam31` and `effectColor0` to `effectColor7`: the same 32 numbers, four
 * to a colour. The generated components (`GlassEffects.generated.tsx`) set them all.
 */
export interface EffectAttributes {
  /** Which package draws it. */
  effectId?: number;
  /** The second it is at; set again, it goes there. */
  effectTime?: number;
  /** How many of its seconds go by in one: 0 stands still, and asks for no frames. */
  effectSpeed?: number;
  /** What it follows by itself, without a render, as bits: 1 the finger or the pointer on it, 2 how the device is held. */
  effectSenses?: number;
}

/** What the element of an image that an effect reads takes besides its `src`. */
export interface EffectImageAttributes {
  /** Which of the effect's images it is, from 0. */
  effectImageSlot?: number;
}

export interface IceViewModel extends OpticalViewModel {
  /** How much of it has frozen, 0 (nothing to see) to 1, which it is unless given. It is clear while thin, and clouds as it thickens. */
  frozen?: number;
}

export interface MeshGradientViewModel extends OpticalViewModel {
  /** The nine control colours of the gradient, row by row from the top left, each a 0xRRGGBB number. */
  meshColors?: readonly number[];
  /** Animation phase of the gradient, in seconds. */
  meshTime?: number;
}
