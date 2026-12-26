import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { LiquidGlass, OpticalImage, OpticalView } from 'glass_kit/src/GlassSurface';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { spacing, type } = GLASS_METRICS;

type SurfacePreset = 'raindrop' | 'frost' | 'liquid';
type DistortPreset = 'bump' | 'pinch' | 'twirl';
type MosaicPreset = 'hex' | 'crystal' | 'kaleidoscope';
type FoldPreset = 'curl' | 'accordion';

interface OpticalPrimitivesState {
  phase: number;
  ripple: number;
  surface: SurfacePreset;
  motionBurst: boolean;
  bloomMode: 'bloom' | 'gloom';
  distort: DistortPreset;
  mosaic: MosaicPreset;
  dissolve: number;
  fold: FoldPreset;
  status: string;
}

/**
 * Interactive sample gallery for NeoValdi's extended optical primitives:
 * - Row 1 (Group A): Conic Gradient, Anisotropic Brushed Metal, Ripple Refraction + ConicSpecular, Raindrop/Frost + MotionBlur
 * - Row 2 (CoreUI Suite): OuterGlow + InnerGlow, BevelEmboss + EmbossColorize, SmoothEmboss, InnerBevelEmboss + InnerShadow
 * - Row 3 (AI): Apple Intelligence EdgeLight perimeter ribbon
 * - Row 4 (Group B): LensFlare + Starshine, SpotVignette, Filmic Bloom/Gloom Glass, Rayleigh Atmosphere Halo
 * - Row 5 (Group C): Bump/Pinch/Twirl Warp Glass, Organic Dissolve, Hex/Crystal Privacy Mosaic Glass, PageCurl/AccordionFold
 */
export class OpticalPrimitivesExhibit extends Exhibit<ExhibitViewModel, OpticalPrimitivesState> {
  state: OpticalPrimitivesState = {
    phase: 0,
    ripple: 0,
    surface: 'raindrop',
    motionBurst: false,
    bloomMode: 'bloom',
    distort: 'bump',
    mosaic: 'hex',
    dissolve: 0.35,
    fold: 'curl',
    status: '点击任意卡片体验 A/B/C 三组长尾光学原语、CoreUI 浮雕全家桶与 AI 边缘流光',
  };

  protected memoryKey(): string {
    return 'opticalPrimitives';
  }

  private onRotatePhase = (): void => {
    const next = (this.state.phase + 0.85) % 6.2831853;
    this.setState({ phase: next, status: `已旋转相位至 ${next.toFixed(2)} rad（Conic / Brushed / Flare / Atmosphere / EdgeLight）` });
  };

  private onTriggerRipple = (): void => {
    const next = this.state.ripple > 0.05 ? 0 : 0.45;
    this.setState({
      ripple: next,
      status: next > 0 ? '已开启 glassRipple 水波纹折射 + glassConicSpecular 角向扫光' : '已复位水波纹折射',
    });
  };

  private onCycleSurface = (): void => {
    const order: SurfacePreset[] = ['raindrop', 'frost', 'liquid'];
    const next = order[(order.indexOf(this.state.surface) + 1) % order.length];
    const burst = next === 'liquid';
    this.setState({
      surface: next,
      motionBurst: burst,
      status: `当前玻璃介质：${next}${burst ? '（glassMotionBlur + glassNoBleed）' : '（glassNoBleed）'}`,
    });
  };

  private onToggleBloom = (): void => {
    const next = this.state.bloomMode === 'bloom' ? 'gloom' : 'bloom';
    this.setState({ bloomMode: next, status: `电影氛围切换为：${next === 'bloom' ? 'glassBloom 高光溢出' : 'glassGloom 暗部柔焦'}` });
  };

  private onCycleDistort = (): void => {
    const order: DistortPreset[] = ['bump', 'pinch', 'twirl'];
    const next = order[(order.indexOf(this.state.distort) + 1) % order.length];
    this.setState({ distort: next, status: `光学畸变切换为：glassDistort="${next}"` });
  };

  private onCycleMosaic = (): void => {
    const order: MosaicPreset[] = ['hex', 'crystal', 'kaleidoscope'];
    const next = order[(order.indexOf(this.state.mosaic) + 1) % order.length];
    this.setState({ mosaic: next, status: `隐私/万花筒折射切换为：glassMosaic="${next}"` });
  };

  private onCycleDissolve = (): void => {
    const steps = [0, 0.35, 0.65];
    const curIdx = steps.findIndex((v) => Math.abs(v - this.state.dissolve) < 0.05);
    const next = steps[(curIdx + 1) % steps.length];
    this.setState({ dissolve: next, status: `柔边溶蚀进度：dissolve=${next.toFixed(2)}` });
  };

  private onToggleFold = (): void => {
    const next: FoldPreset = this.state.fold === 'curl' ? 'accordion' : 'curl';
    this.setState({ fold: next, status: `纸面折纸切换为：pageFold="${next}"` });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const { phase, ripple, surface, motionBurst, bloomMode, distort, mosaic, dissolve, fold, status } = this.state;

    // Use an OpticalView container (not a nested LiquidGlass ExhibitCard) so the LiquidGlass
    // showcase tiles inside stay at glassDepth == 0 and run full backdrop refraction/effects
    // rather than collapsing to flat platters.
    <OpticalView
      width="100%"
      borderRadius={GLASS_METRICS.radius.card}
      padding={spacing.cardPadding}
      marginBottom={spacing.cardGap}
      backgroundColor={theme.surfaceTint}
      borderColor="rgba(255,255,255,0.18)"
      borderWidth={1}
      flexDirection="column"
    >
      <label {...type.title} value="Optical Primitives · A/B/C 质感原语全集" color={primaryText} marginBottom={4} />
      <label {...type.caption} value={status} color={secondaryText} marginBottom={12} />

      {/* Row 1: Group A (Conic, BrushedMetal, Ripple+ConicSpecular, Raindrop/Frost+MotionBlur) */}
      <view flexDirection="row" width="100%" height={64} marginBottom={10}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} squircleN={4}
          conicGradient={true} edgeLightPhase={phase}
          backgroundColor="#FF3B30" backgroundColorEnd="#007AFF" borderColor="#34C759"
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="Conic 角向" color="#FFFFFF" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} squircleN={4}
          brushedMetal={true} bevelEmboss={true} edgeLightPhase={phase}
          backgroundColor="#7C838E"
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="拉丝钛金属" color="#FFFFFF" />
        </OpticalView>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={1.2} bevelWidth={10} refractStrength={11} rimIntensity={0.95}
          glassConicSpecular={true} glassRipple={ripple}
          glassTint="rgba(255,255,255,0.14)"
          alignItems="center" justifyContent="center"
          onTap={this.onTriggerRipple}
        >
          <label {...type.caption} value="水波+角向光" color={primaryText} />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={16} glassMaterial={surface} glassBlurRadius={1.4} bevelWidth={9} refractStrength={10}
          glassNoBleed={true} glassMotionBlur={motionBurst} glassZoomBlur={motionBurst} velX={motionBurst ? 1200 : 0}
          glassTint="rgba(255,255,255,0.12)"
          alignItems="center" justifyContent="center"
          onTap={this.onCycleSurface}
        >
          <label {...type.caption} value={surface === 'liquid' ? '动感+径向糊' : surface} color={primaryText} />
        </LiquidGlass>
      </view>

      {/* Row 2: CoreUI Emboss & Inner/Outer Glow Suite */}
      <view flexDirection="row" width="100%" height={54} marginBottom={10}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={14} backgroundColor="#1E293B" borderColor="#38BDF8" borderWidth={3}
          outerGlow={true} innerGlow={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="内外发光" color="#E0F2FE" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={14} backgroundColor="#4F46E5" borderColor="#A5B4FC"
          bevelEmboss={true} embossColorize={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="着色外斜角" color="#FFFFFF" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={14} backgroundColor="#0D9488"
          smoothEmboss={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="平滑枕浮雕" color="#FFFFFF" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={14} backgroundColor="#334155"
          innerBevelEmboss={true} innerShadow={true}
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="内凹冲压槽" color="#E2E8F0" />
        </OpticalView>
      </view>

      {/* Row 3: Apple Intelligence Perimeter EdgeLight Ribbon */}
      <OpticalView
        width="100%" height={42} marginBottom={10}
        borderRadius={21} squircleN={4}
        edgeLight={true} edgeLightPhase={phase}
        alignItems="center" justifyContent="center"
        onTap={this.onRotatePhase}
      >
        <label {...type.caption} value="Apple Intelligence EdgeLight · 点击旋转流光相位" color={primaryText} />
      </OpticalView>

      {/* Row 4: Group B (LensFlare/Starshine, SpotVignette, Bloom/Gloom Glass, Rayleigh Atmosphere) */}
      <view flexDirection="row" width="100%" height={64} marginBottom={10}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#111827"
          lensFlare={true} sunbeams={true} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="炫光+阳光束" color="#FFFFFF" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#2563EB" backgroundColorEnd="#1E3A8A"
          spotVignette={true} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="聚光暗角" color="#FFFFFF" />
        </OpticalView>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={1.3} bevelWidth={9} refractStrength={9}
          glassBloom={bloomMode === 'bloom'} glassGloom={bloomMode === 'gloom'}
          glassTint="rgba(255,255,255,0.10)"
          alignItems="center" justifyContent="center"
          onTap={this.onToggleBloom}
        >
          <label {...type.caption} value={bloomMode === 'bloom' ? 'Bloom 辉光' : 'Gloom 柔晕'} color={primaryText} />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={32} squircleN={2}
          backgroundColor="#0B1221"
          atmosphereGlow={true} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="大气辉光" color="#E0F2FE" />
        </OpticalView>
      </view>

      {/* Row 5: Group C (Bump/Pinch/Twirl Warp, Dissolve, Hex/Crystal Mosaic, PageCurl/AccordionFold) */}
      <view flexDirection="row" width="100%" height={64}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={0.6} bevelWidth={8} refractStrength={10}
          glassDistort={distort}
          glassTint="rgba(255,255,255,0.08)"
          alignItems="center" justifyContent="center"
          onTap={this.onCycleDistort}
        >
          <label {...type.caption} value={`畸变:${distort}`} color={primaryText} />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#7C3AED" borderColor="#F59E0B"
          dissolve={dissolve} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onCycleDissolve}
        >
          <label {...type.caption} value={`溶蚀:${Math.round(dissolve * 100)}%`} color="#FFFFFF" />
        </OpticalView>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={0.5} bevelWidth={8} refractStrength={8}
          glassMosaic={mosaic}
          glassTint="rgba(255,255,255,0.08)"
          alignItems="center" justifyContent="center"
          onTap={this.onCycleMosaic}
        >
          <label {...type.caption} value={`马赛克:${mosaic}`} color={primaryText} />
        </LiquidGlass>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={14} backgroundColor="#F8FAFC" backgroundColorEnd="#CBD5E1"
          pageFold={fold} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onToggleFold}
        >
          <label {...type.caption} value={fold === 'curl' ? '翻页卷角' : '手风琴折'} color="#0F172A" />
        </OpticalView>
      </view>

      {/* Row 6: New Architectural & Optical Glass (Fluted, Thermal, ChromaticRim, Noir) */}
      <view flexDirection="row" width="100%" height={68} marginTop={8}>
        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={0.35} bevelWidth={10} refractStrength={10}
          glassFluted={true} glassTint="rgba(255,255,255,0.06)"
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="长虹压花玻璃" color={primaryText} />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={0.25} bevelWidth={10} refractStrength={8}
          glassThermal={true} glassTint="rgba(0,0,0,0.02)"
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="FLIR 红外热成像" color="#FFFFFF" />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} glassBlurRadius={0.5} bevelWidth={12} refractStrength={12}
          glassChromaticRim={true} glassTint="rgba(255,255,255,0.08)"
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="棱镜边缘色散" color={primaryText} />
        </LiquidGlass>

        <LiquidGlass
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={16} glassBlurRadius={0.35} bevelWidth={10} refractStrength={8}
          glassNoir={true} glassTint="rgba(255,255,255,0.04)"
          alignItems="center" justifyContent="center"
        >
          <label {...type.caption} value="黑白银盐玻璃" color="#FFFFFF" />
        </LiquidGlass>
      </view>

      {/* Row 7: 3D Tilt Holographic Cards + Kintsugi Ceramic + Quad TapRipple */}
      <view flexDirection="row" width="100%" height={76} marginTop={8}>
        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#1E293B" backgroundColorEnd="#0F172A"
          iridescentFoil={true} tiltX={10} tiltY={-12} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="3D 全息虹彩" color="#FFFFFF" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#94A3B8" backgroundColorEnd="#E2E8F0"
          liquidMercury={true} tiltX={-10} tiltY={12} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="3D 液态镀铬" color="#0F172A" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8}
          borderRadius={16} backgroundColor="#5F8D8B" backgroundColorEnd="#477270"
          ceramicGlaze={true} goldLeaf={true} edgeLightPhase={phase}
          alignItems="center" justifyContent="center"
          onTap={this.onRotatePhase}
        >
          <label {...type.caption} value="汝窑金缮青瓷" color="#F0FDFA" />
        </OpticalView>

        <OpticalView
          flexGrow={1} flexShrink={1} flexBasis={0}
          borderRadius={16} backgroundColor="#2563EB" backgroundColorEnd="#1D4ED8" borderColor="#93C5FD"
          tapRipple={ripple > 0.01 ? ripple : 0.42}
          alignItems="center" justifyContent="center"
          onTap={this.onTriggerRipple}
        >
          <label {...type.caption} value="点击水波纹" color="#FFFFFF" />
        </OpticalView>
      </view>

      {/* Row 8: GPU Image Filter Pipeline (Duotone Poster, 35mm Noir + Halation, Bloom + Sharpen + Glitch) */}
      <view flexDirection="row" width="100%" height={92} marginTop={8}>
        <view flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8} borderRadius={16}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[0].url} objectFit="cover" borderRadius={16}
            imageFilter="duotone" imageVignette={true} imageGrain={true}
          />
          <view width="100%" height="100%" alignItems="center" justifyContent="center">
            <label {...type.caption} value="Duotone 双色调" color="#FFFFFF" />
          </view>
        </view>

        <view flexGrow={1} flexShrink={1} flexBasis={0} marginRight={8} borderRadius={16}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[1 % SAMPLE_PICTURES.length].url} objectFit="cover" borderRadius={16}
            imageFilter="noir" imageHalation={true} imageGrain={true}
          />
          <view width="100%" height="100%" alignItems="center" justifyContent="center">
            <label {...type.caption} value="35mm 黑白光晕" color="#FFFFFF" />
          </view>
        </view>

        <view flexGrow={1} flexShrink={1} flexBasis={0} borderRadius={16}>
          <OpticalImage
            position="absolute" left={0} top={0} width="100%" height="100%"
            src={SAMPLE_PICTURES[2 % SAMPLE_PICTURES.length].url} objectFit="cover" borderRadius={16}
            imageBloom={true} imageSharpen={true} imageGlitch={true}
          />
          <view width="100%" height="100%" alignItems="center" justifyContent="center">
            <label {...type.caption} value="柔光+锐化+故障" color="#FFFFFF" />
          </view>
        </view>
      </view>
    </OpticalView>;
  }
}
