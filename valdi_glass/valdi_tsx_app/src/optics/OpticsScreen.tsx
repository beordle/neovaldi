import { GlassThemeController } from 'glass_kit/src/GlassAppearance';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { LiquidGlass, MeshGradient, OpticalImage, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { OpticalPrimitivesExhibit } from '../exhibits/OpticalPrimitivesExhibit';
import { TahoeGlassViewModel } from '../TahoeGlassApp';
import { GalleryOpticsProvider, GalleryOpticsStore } from '../theme/GalleryOptics';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { GALLERY_THEMES } from '../theme/themes';

const { type } = GLASS_METRICS;

const OPTICS_WALLPAPERS = [
  {
    name: '极光星云',
    colors: [
      0x1e1b4b, 0x3b82f6, 0xec4899,
      0x0f766e, 0x7c3aed, 0xf59e0b,
      0x0f172a, 0x06b6d4, 0x6366f1,
    ],
  },
  {
    name: '日落熔金',
    colors: [
      0x450a0a, 0xea580c, 0xfacc15,
      0x7c2d12, 0xdb2777, 0xfb923c,
      0x1c1917, 0x9333ea, 0xf43f5e,
    ],
  },
  {
    name: '深海翡翠',
    colors: [
      0x022c22, 0x0d9488, 0x38bdf8,
      0x064e3b, 0x10b981, 0x818cf8,
      0x0f172a, 0x0284c7, 0x34d399,
    ],
  },
] as const;

const TABS = [
  { id: 'newcraft', label: '✨ 新增材质与滤镜' },
  { id: 'materials', label: '材质工坊' },
  { id: 'relief', label: 'CoreUI 浮雕' },
  { id: 'cinema', label: '光影剧场' },
  { id: 'warp', label: '畸变与折纸' },
  { id: 'matrix', label: '全览矩阵' },
] as const;

type LabTab = (typeof TABS)[number]['id'];

interface OpticsLabState {
  tab: LabTab;
  wallpaper: number;
  animating: boolean;
  phase: number;
  ripple: number;
  rippleActive: boolean;
  // CoreUI interactive toggles
  cOuterGlow: boolean;
  cInnerGlow: boolean;
  cInnerShadow: boolean;
  cBevel: boolean;
  cSmooth: boolean;
  cInnerBevel: boolean;
  cColorize: boolean;
  // Warp interactive states
  distort: 'bump' | 'pinch' | 'twirl';
  mosaic: 'hex' | 'crystal' | 'kaleidoscope';
  dissolve: number;
  fold: 'curl' | 'accordion';
  blurMode: 'motion' | 'zoom' | 'both';
}

/**
 * Dedicated 5-tab interactive Optics Lab (`?screen=optics`) showcasing all 27 extended
 * iOS 26 / CoreUI / CoreImage / NanoUniverse optical primitives with live animation.
 *
 * @Component
 */
export class OpticsScreen extends StatefulComponent<TahoeGlassViewModel, OpticsLabState> {
  private readonly memory = new ExhibitMemory();
  private readonly themes = new GlassThemeController(GALLERY_THEMES[0].pair);
  private readonly opticsStore = new GalleryOpticsStore();
  private timerId: ReturnType<typeof setInterval> | undefined;

  state: OpticsLabState = {
    tab: 'newcraft',
    wallpaper: 0,
    animating: true,
    phase: 0.4,
    ripple: 0,
    rippleActive: false,
    cOuterGlow: true,
    cInnerGlow: false,
    cInnerShadow: false,
    cBevel: true,
    cSmooth: false,
    cInnerBevel: false,
    cColorize: true,
    distort: 'twirl',
    mosaic: 'kaleidoscope',
    dissolve: 0.25,
    fold: 'curl',
    blurMode: 'both',
  };

  onCreate(): void {
    this.timerId = setInterval(() => {
      const s = this.state;
      if (!s.animating && !s.rippleActive) return;
      const nextPhase = s.animating ? (s.phase + 0.045) % 6.2831853 : s.phase;
      let nextRipple = s.ripple;
      let nextRippleActive = s.rippleActive;
      if (s.rippleActive) {
        nextRipple += 0.032;
        if (nextRipple >= 1.0) {
          nextRipple = 0;
          nextRippleActive = false;
        }
      }
      this.setState({ phase: nextPhase, ripple: nextRipple, rippleActive: nextRippleActive });
    }, 33);
  }

  onDestroy(): void {
    if (this.timerId !== undefined) {
      clearInterval(this.timerId);
      this.timerId = undefined;
    }
  }

  private onSelectTab = (tab: LabTab): void => this.setState({ tab });
  private onCycleWallpaper = (): void => this.setState({ wallpaper: (this.state.wallpaper + 1) % OPTICS_WALLPAPERS.length });
  private onToggleAnim = (): void => this.setState({ animating: !this.state.animating });
  private onLaunchRipple = (): void => this.setState({ ripple: 0.04, rippleActive: true });

  private renderPill(label: string, active: boolean, onTap: () => void): void {
    <OpticalView
      paddingLeft={14}
      paddingRight={14}
      height={32}
      marginRight={8}
      marginBottom={6}
      borderRadius={16}
      squircleN={4}
      backgroundColor={active ? '#3B82F6' : 'rgba(15,23,42,0.58)'}
      borderColor={active ? '#93C5FD' : 'rgba(255,255,255,0.22)'}
      borderWidth={1}
      bevelEmboss={active}
      outerGlow={active}
      alignItems="center"
      justifyContent="center"
      onTap={onTap}
    >
      <label {...type.caption} value={label} color="#FFFFFF" />
    </OpticalView>;
  }

  private renderMaterialsTab(): void {
    const { phase, ripple } = this.state;
    <view flexDirection="column" width="100%">
      {/* Hero Apple Card style Anisotropic Brushed Titanium */}
      <OpticalView
        width="100%"
        height={176}
        marginBottom={14}
        borderRadius={24}
        squircleN={4.5}
        backgroundColor="#8A929E"
        backgroundColorEnd="#5B626E"
        brushedMetal={true}
        bevelEmboss={true}
        edgeLightPhase={phase}
        padding={20}
        flexDirection="column"
        justifyContent="space-between"
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center">
          <label {...type.title} value="TITANIUM · 各向异性拉丝金属" color="#FFFFFF" />
          <OpticalView
            width={42}
            height={28}
            borderRadius={7}
            backgroundColor="#EAB308"
            borderColor="#FEF08A"
            bevelEmboss={true}
            embossColorize={true}
            brushedMetal={true}
            edgeLightPhase={phase}
          />
        </view>
        <label {...type.caption} value="brushedMetal + bevelEmboss · 移动指针或自动相位旋转蝴蝶结高光" color="rgba(255,255,255,0.85)" />
      </OpticalView>

      {/* Two large live glass surfaces: Raindrop & Frost */}
      <view flexDirection="row" width="100%" height={150} marginBottom={14}>
        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          marginRight={12}
          borderRadius={24}
          glassMaterial="raindrop"
          glassBlurRadius={1.5}
          bevelWidth={12}
          refractStrength={12}
          rimIntensity={0.95}
          glassNoBleed={true}
          glassTint="rgba(255,255,255,0.08)"
          padding={16}
          flexDirection="column"
          justifyContent="space-between"
        >
          <label {...type.title} value="Raindrop 雨滴玻璃" color="#FFFFFF" />
          <label {...type.caption} value="glassMaterial='raindrop' + glassNoBleed · 双尺度微透镜倒像折射" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          borderRadius={24}
          glassMaterial="frost"
          glassBlurRadius={1.6}
          bevelWidth={12}
          refractStrength={10}
          rimIntensity={0.95}
          glassNoBleed={true}
          glassTint="rgba(235,246,255,0.12)"
          padding={16}
          flexDirection="column"
          justifyContent="space-between"
        >
          <label {...type.title} value="Frost 极地结霜" color="#FFFFFF" />
          <label {...type.caption} value="glassMaterial='frost' + glassNoBleed · 冰晶法线微扰与边缘霜白" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>
      </view>

      {/* Interactive Ripple + ConicSpecular Glass + Conic Dial */}
      <view flexDirection="row" width="100%" height={138}>
        <LiquidGlass
          flexGrow={2}
          flexShrink={1}
          flexBasis={0}
          marginRight={12}
          borderRadius={24}
          glassBlurRadius={1.0}
          bevelWidth={12}
          refractStrength={13}
          rimIntensity={1.15}
          glassConicSpecular={true}
          glassRipple={ripple}
          glassTint="rgba(255,255,255,0.10)"
          padding={16}
          flexDirection="column"
          justifyContent="space-between"
          onTap={this.onLaunchRipple}
        >
          <label {...type.title} value="点击发射水波纹 · Ripple + ConicSpecular" color="#FFFFFF" />
          <label {...type.caption} value={`glassRipple=${ripple.toFixed(2)} · 触控点扩散物理水波环 + 双瓣角向棱镜扫光`} color="rgba(255,255,255,0.85)" />
        </LiquidGlass>

        <OpticalView
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          borderRadius={69}
          squircleN={2}
          conicGradient={true}
          edgeLightPhase={phase}
          backgroundColor="#FF3B30"
          backgroundColorEnd="#007AFF"
          borderColor="#34C759"
          bevelEmboss={true}
          alignItems="center"
          justifyContent="center"
        >
          <label {...type.caption} value="Conic 色轮" color="#FFFFFF" />
        </OpticalView>
      </view>
    </view>;
  }

  private renderReliefTab(): void {
    const s = this.state;
    <view flexDirection="column" width="100%">
      {/* Live Combinator Stage */}
      <OpticalView
        width="100%"
        height={146}
        marginBottom={14}
        borderRadius={28}
        squircleN={4.2}
        backgroundColor="#312E81"
        backgroundColorEnd="#1E1B4B"
        borderColor="#60A5FA"
        borderWidth={s.cOuterGlow || s.cInnerGlow ? 3 : 0}
        outerGlow={s.cOuterGlow}
        innerGlow={s.cInnerGlow}
        innerShadow={s.cInnerShadow}
        bevelEmboss={s.cBevel}
        smoothEmboss={s.cSmooth}
        innerBevelEmboss={s.cInnerBevel}
        embossColorize={s.cColorize}
        padding={20}
        alignItems="center"
        justifyContent="center"
        flexDirection="column"
      >
        <label {...type.title} value="CoreUI 自由组合浮雕舞台" color="#FFFFFF" marginBottom={6} />
        <label {...type.caption} value="点击下方任意开关实时叠加/拆解 7 种 CoreUI 解析 SDF 光影材质" color="#BFDBFE" />
      </OpticalView>

      {/* Interactive Toggle Bar */}
      <view flexDirection="row" flexWrap="wrap" marginBottom={14}>
        {this.renderPill('outerGlow 外发光', s.cOuterGlow, () => this.setState({ cOuterGlow: !s.cOuterGlow }))}
        {this.renderPill('innerGlow 内发光', s.cInnerGlow, () => this.setState({ cInnerGlow: !s.cInnerGlow }))}
        {this.renderPill('innerShadow 内阴影', s.cInnerShadow, () => this.setState({ cInnerShadow: !s.cInnerShadow }))}
        {this.renderPill('bevelEmboss 外斜角', s.cBevel, () => this.setState({ cBevel: !s.cBevel }))}
        {this.renderPill('smoothEmboss 枕浮雕', s.cSmooth, () => this.setState({ cSmooth: !s.cSmooth }))}
        {this.renderPill('innerBevelEmboss 内凹', s.cInnerBevel, () => this.setState({ cInnerBevel: !s.cInnerBevel }))}
        {this.renderPill('embossColorize 着色', s.cColorize, () => this.setState({ cColorize: !s.cColorize }))}
      </view>

      {/* 4 Preset Comparison Cards */}
      <view flexDirection="row" width="100%" height={108}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={20} backgroundColor="#0F172A" borderColor="#38BDF8" borderWidth={3}
          outerGlow={true} innerGlow={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="霓虹双辉" color="#E0F2FE" />
        </OpticalView>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={20} backgroundColor="#4F46E5" borderColor="#C7D2FE"
          bevelEmboss={true} embossColorize={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="宝石外斜角" color="#FFFFFF" />
        </OpticalView>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={20} backgroundColor="#0D9488"
          smoothEmboss={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="温润枕浮雕" color="#FFFFFF" />
        </OpticalView>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={20} backgroundColor="#334155"
          innerBevelEmboss={true} innerShadow={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="冲压雕刻槽" color="#E2E8F0" />
        </OpticalView>
      </view>
    </view>;
  }

  private renderCinemaTab(): void {
    const { phase } = this.state;
    <view flexDirection="column" width="100%">
      {/* Apple Intelligence Full-Width Animated EdgeLight Banner */}
      <OpticalView
        width="100%"
        height={88}
        marginBottom={14}
        borderRadius={26}
        squircleN={4}
        edgeLight={true}
        edgeLightPhase={phase}
        alignItems="center"
        justifyContent="center"
        flexDirection="column"
      >
        <label {...type.title} value="Apple Intelligence · EdgeLight 流体光带" color="#FFFFFF" marginBottom={4} />
        <label {...type.caption} value="双频有机波纹扰动 + OKLab 三色闭合流光（120Hz 相位连续驱动）" color="rgba(255,255,255,0.86)" />
      </OpticalView>

      {/* LensFlare + Sunbeams & Rayleigh Atmosphere Orb */}
      <view flexDirection="row" width="100%" height={154} marginBottom={14}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={12}
          borderRadius={24} backgroundColor="#0B1020"
          lensFlare={true} sunbeams={true} edgeLightPhase={phase}
          padding={16} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="镜头炫光 + 12 束阳光" color="#FFFFFF" />
          <label {...type.caption} value="lensFlare + sunbeams · RGB 衍射环、6 瓣星芒与旋转体积光柱" color="rgba(255,255,255,0.82)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={77} squircleN={2} backgroundColor="#050B18"
          atmosphereGlow={true} edgeLightPhase={phase}
          alignItems="center" justifyContent="center" flexDirection="column"
        >
          <label {...type.title} value="瑞利大气球" color="#E0F2FE" marginBottom={4} />
          <label {...type.caption} value="atmosphereGlow · 蓝→琥珀日落" color="#93C5FD" />
        </OpticalView>
      </view>

      {/* SpotVignette + Bloom vs Gloom Glass */}
      <view flexDirection="row" width="100%" height={132}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#2563EB" backgroundColorEnd="#1E3A8A"
          spotVignette={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="聚光暗角" color="#FFFFFF" />
          <label {...type.caption} value="spotVignette" color="#DBEAFE" />
        </OpticalView>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} glassBlurRadius={1.2} bevelWidth={10} refractStrength={10}
          glassBloom={true} glassTint="rgba(255,255,255,0.08)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="Bloom 辉光" color="#FFFFFF" />
          <label {...type.caption} value="glassBloom" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} glassBlurRadius={1.2} bevelWidth={10} refractStrength={10}
          glassGloom={true} glassTint="rgba(15,23,42,0.14)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="Gloom 柔晕" color="#FFFFFF" />
          <label {...type.caption} value="glassGloom" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>
      </view>
    </view>;
  }

  private renderWarpTab(): void {
    const { phase, distort, mosaic, dissolve, fold, blurMode } = this.state;
    <view flexDirection="column" width="100%">
      {/* Row 1: Large Distort Lens + Mosaic/Kaleidoscope */}
      <view flexDirection="row" width="100%" height={156} marginBottom={14}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={12}
          borderRadius={24} glassBlurRadius={0.4} bevelWidth={10} refractStrength={12}
          glassDistort={distort} glassTint="rgba(255,255,255,0.06)"
          padding={16} flexDirection="column" justifyContent="space-between"
          onTap={() => {
            const order: ('bump' | 'pinch' | 'twirl')[] = ['bump', 'pinch', 'twirl'];
            this.setState({ distort: order[(order.indexOf(distort) + 1) % order.length] });
          }}
        >
          <label {...type.title} value={`光学畸变 · ${distort}`} color="#FFFFFF" />
          <label {...type.caption} value="点击切换 bump(凸起) / pinch(吸入) / twirl(漩涡)" color="rgba(255,255,255,0.86)" />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={24} glassBlurRadius={0.35} bevelWidth={10} refractStrength={10}
          glassMosaic={mosaic} glassTint="rgba(255,255,255,0.06)"
          padding={16} flexDirection="column" justifyContent="space-between"
          onTap={() => {
            const order: ('hex' | 'crystal' | 'kaleidoscope')[] = ['hex', 'crystal', 'kaleidoscope'];
            this.setState({ mosaic: order[(order.indexOf(mosaic) + 1) % order.length] });
          }}
        >
          <label {...type.title} value={`马赛克/万花筒 · ${mosaic}`} color="#FFFFFF" />
          <label {...type.caption} value="点击切换 hex / crystal / kaleidoscope(6折镜)" color="rgba(255,255,255,0.86)" />
        </LiquidGlass>
      </view>

      {/* Row 2: MotionBlur + ZoomBlur Glass, Organic Dissolve, PageCurl/Accordion */}
      <view flexDirection="row" width="100%" height={148}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} glassBlurRadius={0.5} bevelWidth={10} refractStrength={10}
          glassMotionBlur={blurMode === 'motion' || blurMode === 'both'}
          glassZoomBlur={blurMode === 'zoom' || blurMode === 'both'}
          velX={blurMode === 'motion' || blurMode === 'both' ? 1400 : 0}
          glassTint="rgba(255,255,255,0.08)"
          padding={14} flexDirection="column" justifyContent="space-between"
          onTap={() => {
            const order: ('motion' | 'zoom' | 'both')[] = ['motion', 'zoom', 'both'];
            this.setState({ blurMode: order[(order.indexOf(blurMode) + 1) % order.length] });
          }}
        >
          <label {...type.title} value={`动感模糊 · ${blurMode}`} color="#FFFFFF" />
          <label {...type.caption} value="点击切 motion / zoom / both" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#7C3AED" borderColor="#F59E0B" borderWidth={2}
          dissolve={dissolve} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
          onTap={() => {
            const steps = [0, 0.25, 0.5, 0.72];
            const idx = steps.findIndex((v) => Math.abs(v - dissolve) < 0.05);
            this.setState({ dissolve: steps[(idx + 1) % steps.length] });
          }}
        >
          <label {...type.title} value={`柔边溶蚀 ${Math.round(dissolve * 100)}%`} color="#FFFFFF" />
          <label {...type.caption} value="点击推进溶蚀（含灼热前沿）" color="#FEF3C7" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={20} backgroundColor="#F8FAFC" backgroundColorEnd="#CBD5E1"
          pageFold={fold} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
          onTap={() => this.setState({ fold: fold === 'curl' ? 'accordion' : 'curl' })}
        >
          <label {...type.title} value={fold === 'curl' ? '物理翻页卷角' : '手风琴多折'} color="#0F172A" />
          <label {...type.caption} value="点击切换 curl / accordion" color="#475569" />
        </OpticalView>
      </view>
    </view>;
  }

  private renderNewCraftTab(): void {
    const { phase } = this.state;
    <view flexDirection="column" width="100%">
      {/* Hero Row A: GPU Image Filter Pipeline (Duotone Poster, 35mm Noir + Halation, Bloom + Sharpen + Glitch) */}
      <view flexDirection="row" width="100%" height={164}>
        <view flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10} borderRadius={22}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[0].url} objectFit="cover" borderRadius={22}
            imageFilter="duotone" imageVignette={true} imageGrain={true}
          />
          <view width="100%" height="100%" padding={14} flexDirection="column" justifyContent="space-between">
            <label {...type.title} value="Duotone 双色调海报" color="#FFFFFF" />
            <label {...type.caption} value="imageFilter='duotone' · 歌单封面三段双色" color="rgba(255,255,255,0.92)" />
          </view>
        </view>

        <view flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10} borderRadius={22}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[1 % SAMPLE_PICTURES.length].url} objectFit="cover" borderRadius={22}
            imageFilter="noir" imageHalation={true} imageGrain={true} imageVignette={true}
          />
          <view width="100%" height="100%" padding={14} flexDirection="column" justifyContent="space-between">
            <label {...type.title} value="35mm 黑白胶片光晕" color="#FFFFFF" />
            <label {...type.caption} value="noir + imageHalation + imageGrain" color="rgba(255,255,255,0.90)" />
          </view>
        </view>

        <view flexGrow={1} flexShrink={1} flexBasis={0} borderRadius={22}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[2 % SAMPLE_PICTURES.length].url} objectFit="cover" borderRadius={22}
            imageBloom={true} imageSharpen={true} imageGlitch={true}
          />
          <view width="100%" height="100%" padding={14} flexDirection="column" justifyContent="space-between">
            <label {...type.title} value="柔光晕 + 锐化 + 故障" color="#FFFFFF" />
            <label {...type.caption} value="imageBloom + imageSharpen + imageGlitch" color="rgba(255,255,255,0.90)" />
          </view>
        </view>
      </view>

      {/* Hero Row B: Interactive Quad TapRipple + 3D Tilt Holographic Quartet */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={22} backgroundColor="#2563EB" backgroundColorEnd="#1D4ED8" borderColor="#93C5FD"
          tapRipple={(phase * 0.35) % 1.0}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="全组件流体触控波纹" color="#FFFFFF" />
          <label {...type.caption} value="tapRipple · 扩散波峰 + 边缘光传导" color="rgba(219,234,254,0.90)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={22} backgroundColor="#1E293B" backgroundColorEnd="#0F172A"
          iridescentFoil={true}
          tiltX={Math.sin(phase * 0.9) * 14}
          tiltY={Math.cos(phase * 0.7) * 16}
          edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="3D 倾斜全息虹彩" color="#FFFFFF" />
          <label {...type.caption} value="tiltX/tiltY -> iridescentFoil" color="rgba(226,232,240,0.90)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={22} backgroundColor="#94A3B8" backgroundColorEnd="#E2E8F0"
          liquidMercury={true}
          tiltX={Math.cos(phase * 0.8) * 14}
          tiltY={Math.sin(phase * 0.8) * 15}
          edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="3D 倾斜液态镀铬" color="#0F172A" />
          <label {...type.caption} value="tiltX/tiltY -> liquidMercury" color="#334155" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#312E81" backgroundColorEnd="#581C87"
          prismCrystal={true}
          tiltX={Math.sin(phase * 0.75 + 1.0) * 15}
          tiltY={Math.cos(phase * 0.85 + 0.5) * 15}
          edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="3D 倾斜钻石火彩" color="#FFFFFF" />
          <label {...type.caption} value="tiltX/tiltY -> prismCrystal" color="rgba(233,213,255,0.90)" />
        </OpticalView>
      </view>

      {/* Row 3: ChromaticRim Glass, IridescentFoil, CarbonWeave */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} glassBlurRadius={0.6} bevelWidth={12} refractStrength={12}
          glassChromaticRim={true}
          glassTint="rgba(255,255,255,0.08)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="棱镜边缘色散" color="#FFFFFF" />
          <label {...type.caption} value="glassChromaticRim · 倒角三通道 RGB 光学色散" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#1E293B" backgroundColorEnd="#334155"
          iridescentFoil={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="薄膜干涉虹彩箔" color="#FFFFFF" />
          <label {...type.caption} value="iridescentFoil · 全息钛金珠光干涉" color="rgba(255,255,255,0.85)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#111827" backgroundColorEnd="#1F2937"
          carbonWeave={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="2×2 斜纹碳纤维" color="#F8FAFC" />
          <label {...type.caption} value="carbonWeave · 双轴正交各向异性织纹" color="rgba(248,250,252,0.78)" />
        </OpticalView>
      </view>

      {/* Row 4: CausticWater, FilmHalation, AuroraSilk */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#0C4A6E" backgroundColorEnd="#0E7490"
          causticWater={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="流体折射焦散水纹" color="#FFFFFF" />
          <label {...type.caption} value="causticWater · 双层折射光网 + 微色散" color="rgba(224,242,254,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#27272A" backgroundColorEnd="#B45309"
          filmHalation={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="35mm 胶片光晕" color="#FEF3C7" />
          <label {...type.caption} value="filmHalation · 亮度加权银盐颗粒 + 暖红高光晕染" color="rgba(254,243,199,0.84)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#0F172A" backgroundColorEnd="#1E1B4B"
          auroraSilk={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="OKLab 丝绸极光幕" color="#FFFFFF" />
          <label {...type.caption} value="auroraSilk · 三层域扭曲柔光丝绸极光" color="rgba(224,231,255,0.88)" />
        </OpticalView>
      </view>

      {/* Row 5: Fluted Architectural Glass, Thermal Infrared Glass, CRT Scanline */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} glassBlurRadius={0.35} bevelWidth={10} refractStrength={10}
          glassFluted={true}
          glassTint="rgba(255,255,255,0.06)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="长虹压花玻璃" color="#FFFFFF" />
          <label {...type.caption} value="glassFluted · 柱面透镜周期折射 + 脊线高光" color="rgba(255,255,255,0.86)" />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} glassBlurRadius={0.25} bevelWidth={10} refractStrength={8}
          glassThermal={true}
          glassTint="rgba(0,0,0,0.02)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="FLIR 红外热成像" color="#FFFFFF" />
          <label {...type.caption} value="glassThermal · 5 段铁红热力图 + 等温线" color="rgba(254,243,199,0.88)" />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={20} backgroundColor="#064E3B" backgroundColorEnd="#10B981"
          crtScanline={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="Trinitron CRT 磷光管" color="#ECFDF5" />
          <label {...type.caption} value="crtScanline · RGB 三色栅格 + 扫描线" color="rgba(209,250,229,0.88)" />
        </OpticalView>
      </view>

      {/* Row 6: HalftoneDots, VelvetSuede, LiquidMercury */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#F43F5E" backgroundColorEnd="#F59E0B"
          halftoneDots={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="波普半调网点" color="#FFFFFF" />
          <label {...type.caption} value="halftoneDots · 45° 旋转抗锯齿印刷网点" color="rgba(255,255,255,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#4C1D95" backgroundColorEnd="#7C3AED"
          velvetSuede={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="天鹅绒逆光绒面" color="#FFFFFF" />
          <label {...type.caption} value="velvetSuede · Charlie 掠射绒光 + 随动绒毛" color="rgba(237,233,254,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#94A3B8" backgroundColorEnd="#E2E8F0"
          liquidMercury={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="液态水银镀铬" color="#0F172A" />
          <label {...type.caption} value="liquidMercury · 棚拍柔光箱反射 + 流动法线" color="#334155" />
        </OpticalView>
      </view>

      {/* Row 7: StarfieldNebula + GlassNoir */}
      <view flexDirection="row" width="100%" height={140} marginTop={12}>
        <OpticalView
          flexGrow={2} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#020617" backgroundColorEnd="#0F172A"
          starfieldNebula={true} edgeLightPhase={phase}
          padding={16} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="深空星云与视差星空" color="#FFFFFF" />
          <label {...type.caption} value="starfieldNebula · 双层随动视差恒星 + 宇宙星云尘埃带" color="rgba(224,242,254,0.86)" />
        </OpticalView>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} glassBlurRadius={0.35} bevelWidth={10} refractStrength={8}
          glassNoir={true}
          glassTint="rgba(255,255,255,0.04)"
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="黑白银盐电影" color="#FFFFFF" />
          <label {...type.caption} value="glassNoir · 高反差黑白银盐" color="rgba(255,255,255,0.85)" />
        </LiquidGlass>
      </view>

      {/* Row 8: WoodGrain, MarbleVein + GoldLeaf (Kintsugi), Guilloche */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#78350F" backgroundColorEnd="#451A03"
          woodGrain={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="胡桃木年轮木纹" color="#FEF3C7" />
          <label {...type.caption} value="woodGrain · 域扭曲年轮 + 清漆光泽" color="rgba(254,243,199,0.86)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#18181B" backgroundColorEnd="#27272A"
          marbleVein={true} goldLeaf={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="黑金大理石 · 金缮" color="#FEF08A" />
          <label {...type.caption} value="marbleVein + goldLeaf · 矿物脉络叠加金箔裂纹" color="rgba(254,240,138,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#1E3A8A" backgroundColorEnd="#172554"
          guilloche={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="腕表矶镂雕纹" color="#FFFFFF" />
          <label {...type.caption} value="guilloche · 玫瑰线车床双频干涉雕花" color="rgba(219,234,254,0.88)" />
        </OpticalView>
      </view>

      {/* Row 9: BrushedCopper, PearlescentShell, TopoContour */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#9A3412" backgroundColorEnd="#7C2D12"
          brushedCopper={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="拉丝红铜包浆" color="#FFEDD5" />
          <label {...type.caption} value="brushedCopper · 发丝拉丝 + 边缘铜绿包浆" color="rgba(255,237,213,0.86)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#E2E8F0" backgroundColorEnd="#F8FAFC"
          pearlescentShell={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="天然贝母珠光" color="#0F172A" />
          <label {...type.caption} value="pearlescentShell · 鲍鱼壳珍珠母柔和虹彩" color="#334155" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#064E3B" backgroundColorEnd="#022C22"
          topoContour={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="等高线地形图" color="#ECFDF5" />
          <label {...type.caption} value="topoContour · 主/次抗锯齿海拔等高线" color="rgba(167,243,208,0.88)" />
        </OpticalView>
      </view>

      {/* Row 10: LeatherGrain, PrismCrystal, GlitchChroma */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#451A03" backgroundColorEnd="#292524"
          leatherGrain={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="荔枝纹小牛皮" color="#FEF3C7" />
          <label {...type.caption} value="leatherGrain · Voronoi 皮革凹凸法线场" color="rgba(254,243,199,0.85)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#312E81" backgroundColorEnd="#581C87"
          prismCrystal={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="多面体钻石火彩" color="#FFFFFF" />
          <label {...type.caption} value="prismCrystal · 宝石切面法线 + 随动光谱火彩" color="rgba(233,213,255,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#0F172A" backgroundColorEnd="#3B0764"
          crtScanline={true} glitchChroma={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="赛博故障错位" color="#FFFFFF" />
          <label {...type.caption} value="glitchChroma + crtScanline · RGB 扫描撕裂" color="rgba(103,232,249,0.90)" />
        </OpticalView>
      </view>

      {/* Row 11: Terrazzo, CeramicGlaze + GoldLeaf, DamascusSteel */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#E7E5E4" backgroundColorEnd="#D6D3D1"
          terrazzo={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="水磨石骨料" color="#1C1917" />
          <label {...type.caption} value="terrazzo · 多色矿物碎石 + 哑光基体" color="#44403C" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#5F8D8B" backgroundColorEnd="#477270"
          ceramicGlaze={true} goldLeaf={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="汝窑青瓷 · 金缮" color="#F0FDFA" />
          <label {...type.caption} value="ceramicGlaze + goldLeaf · 冰裂开片" color="rgba(240,253,250,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#334155" backgroundColorEnd="#1E293B"
          damascusSteel={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="大马士革锻造钢" color="#F8FAFC" />
          <label {...type.caption} value="damascusSteel · 折叠钢带金属光" color="rgba(226,232,240,0.86)" />
        </OpticalView>
      </view>

      {/* Row 12: HammeredMetal, WashiPaper, LinenFabric */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#B45309" backgroundColorEnd="#92400E"
          hammeredMetal={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="手工锤纹黄铜" color="#FEF3C7" />
          <label {...type.caption} value="hammeredMetal · Voronoi 凹坑锤印" color="rgba(254,243,199,0.86)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#F5F0E6" backgroundColorEnd="#EAE2D3"
          washiPaper={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="手工和纸宣纸" color="#292524" />
          <label {...type.caption} value="washiPaper · 楮皮长纤维暖白散射" color="#57534E" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#1E3A5F" backgroundColorEnd="#172554"
          linenFabric={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="亚麻丹宁织布" color="#EFF6FF" />
          <label {...type.caption} value="linenFabric · 有机经纬粗细织纹" color="rgba(219,234,254,0.86)" />
        </OpticalView>
      </view>

      {/* Row 13: OilSlick, SparkleGlitter, BokehLights */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#09090B" backgroundColorEnd="#18181B"
          oilSlick={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="液态油膜虹彩" color="#FFFFFF" />
          <label {...type.caption} value="oilSlick · 黑底域扭曲肥皂泡干涉" color="rgba(255,255,255,0.86)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#1E1B4B" backgroundColorEnd="#312E81"
          sparkleGlitter={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="微晶星砂闪粉" color="#FFFFFF" />
          <label {...type.caption} value="sparkleGlitter · 随动离散微晶闪烁" color="rgba(224,231,255,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#0F172A" backgroundColorEnd="#1E1B4B"
          bokehLights={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="大光圈散景光斑" color="#FFFFFF" />
          <label {...type.caption} value="bokehLights · 多层景深柔焦光斑" color="rgba(241,245,249,0.86)" />
        </OpticalView>
      </view>

      {/* Row 14: LavaMagma, StainedGlass, EqualizerWave */}
      <view flexDirection="row" width="100%" height={148} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#1C1917" backgroundColorEnd="#292524"
          lavaMagma={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="熔岩玄武岩裂隙" color="#FEF08A" />
          <label {...type.caption} value="lavaMagma · 冷却岩壳 + 脉动炽热岩浆" color="rgba(254,240,138,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={10}
          borderRadius={22} backgroundColor="#1E293B" backgroundColorEnd="#334155"
          stainedGlass={true}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="哥特彩绘玻璃" color="#FFFFFF" />
          <label {...type.caption} value="stainedGlass · Voronoi 透光彩片 + 铅条" color="rgba(255,255,255,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={22} backgroundColor="#020617" backgroundColorEnd="#0F172A"
          equalizerWave={true} edgeLightPhase={phase}
          padding={14} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="谐波声波共振" color="#FFFFFF" />
          <label {...type.caption} value="equalizerWave · 多频发光声波丝带" color="rgba(224,242,254,0.88)" />
        </OpticalView>
      </view>

      {/* Row 15: CircuitBoard, HoneycombGrid, SonarRadar, BlueprintGrid */}
      <view flexDirection="row" width="100%" height={140} marginTop={12}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={20} backgroundColor="#064E3B" backgroundColorEnd="#022C22"
          circuitBoard={true} edgeLightPhase={phase}
          padding={12} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="镀金 PCB 电路" color="#ECFDF5" />
          <label {...type.caption} value="circuitBoard" color="rgba(167,243,208,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={20} backgroundColor="#1E293B" backgroundColorEnd="#0F172A"
          honeycombGrid={true}
          padding={12} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="声学蜂巢网" color="#F8FAFC" />
          <label {...type.caption} value="honeycombGrid" color="rgba(226,232,240,0.85)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={20} backgroundColor="#022C22" backgroundColorEnd="#052E16"
          sonarRadar={true} edgeLightPhase={phase}
          padding={12} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="声呐雷达波" color="#D1FAE5" />
          <label {...type.caption} value="sonarRadar" color="rgba(167,243,208,0.88)" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={20} backgroundColor="#1D4ED8" backgroundColorEnd="#1E3A8A"
          blueprintGrid={true}
          padding={12} flexDirection="column" justifyContent="space-between"
        >
          <label {...type.title} value="工程蓝图网格" color="#EFF6FF" />
          <label {...type.caption} value="blueprintGrid" color="rgba(219,234,254,0.88)" />
        </OpticalView>
      </view>
    </view>;
  }

  onRender(): void {
    const safeTop = this.viewModel?.safeAreaTop ?? 0;
    const safeBottom = this.viewModel?.safeAreaBottom ?? 0;
    const { tab, wallpaper, animating, phase } = this.state;
    const wp = OPTICS_WALLPAPERS[wallpaper];

    <GlassThemeProvider value={this.themes.store}>
      <GalleryOpticsProvider value={this.opticsStore}>
        <view width="100%" height="100%">
          <MeshGradient
            position="absolute"
            top={0}
            left={0}
            right={0}
            bottom={0}
            compositorLayer="background"
            meshColors={wp.colors}
            meshTime={phase * 0.45}
          />
          <scroll
            width="100%"
            height="100%"
            paddingTop={safeTop + 56}
            paddingBottom={safeBottom + 40}
            paddingLeft={18}
            paddingRight={18}
          >
            <view width="100%" maxWidth={860} alignSelf="center" flexDirection="column">
              {/* Top Header + Controls */}
              <view flexDirection="row" justifyContent="space-between" alignItems="center" marginBottom={12} flexWrap="wrap">
                <view flexDirection="column" marginBottom={6}>
                  <label {...type.title} value="NeoValdi 光学实验室 · 67 项原语 + 图片 GPU 滤镜管线" color="#FFFFFF" marginBottom={2} />
                  <label {...type.caption} value={`当前壁纸：${wp.name} · 全部单一真源 WGSL 解析渲染（Vulkan / Metal / WebGPU / WebGL2）`} color="rgba(255,255,255,0.78)" />
                </view>
                <view flexDirection="row">
                  {this.renderPill(`壁纸: ${wp.name}`, false, this.onCycleWallpaper)}
                  {this.renderPill(animating ? '暂停动画' : '播放动画', animating, this.onToggleAnim)}
                </view>
              </view>

              {/* 5-Tab Bar */}
              <view flexDirection="row" flexWrap="wrap" marginBottom={16}>
                {TABS.map((t) => this.renderPill(t.label, tab === t.id, () => this.onSelectTab(t.id)))}
              </view>

              {/* Active Stage */}
              {tab === 'newcraft' ? this.renderNewCraftTab() : null}
              {tab === 'materials' ? this.renderMaterialsTab() : null}
              {tab === 'relief' ? this.renderReliefTab() : null}
              {tab === 'cinema' ? this.renderCinemaTab() : null}
              {tab === 'warp' ? this.renderWarpTab() : null}
              {tab === 'matrix' ? <OpticalPrimitivesExhibit memory={this.memory} /> : null}
            </view>
          </scroll>
        </view>
      </GalleryOpticsProvider>
    </GlassThemeProvider>;
  }
}
