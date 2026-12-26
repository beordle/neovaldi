import { GlassThemeController } from 'glass_kit/src/GlassAppearance';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { LiquidGlass, MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { OpticalPrimitivesExhibit } from '../exhibits/OpticalPrimitivesExhibit';
import { TahoeGlassViewModel } from '../TahoeGlassApp';
import { GalleryOpticsProvider, GalleryOpticsStore } from '../theme/GalleryOptics';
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
    tab: 'materials',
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
                  <label {...type.title} value="NeoValdi 光学实验室 · 27 项 iOS 26 / CoreUI / CoreImage 原语" color="#FFFFFF" marginBottom={2} />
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
