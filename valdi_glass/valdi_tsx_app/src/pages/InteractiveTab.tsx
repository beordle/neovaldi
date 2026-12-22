import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import {
  CALC_ROWS,
  CAL_WEEKS,
  CAROUSEL_SLIDES,
  FILTER_CHIPS,
  GLASS_MATERIALS,
  MENU_CHOICES,
  NAV_ITEMS,
  PICKER_MODES,
  REACTION_EMOJIS,
  SWATCH_COLORS,
  TahoeGlassController,
  ThemeTokens,
} from '../theme/tokens';

export function renderInteractiveTab(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint, mergeLabel,
    segTrackW, segItemW, segIndicatorW, segIndicatorH, segIndicatorX, segIndicatorY,
    sliderTrackW, sliderFillW, liveRefract, activeMatFlags, cardBlur,
    starSize, starPad, activeMergeGap, sheetH, sheetBottom, sheetProgress,
  } = t;
          <view flexDirection="column" width="100%">
            {/* Q. Top Row: 2x iOS 26 Vertical Capsule Sliders (L3851) + Pull-to-Refresh Liquid Droplet (L9542) */}
            <view flexDirection="row" height={178} marginBottom={14}>
              {/* Left: Brightness & Volume Vertical Liquid Capsules with 0.55 Rubber-Band Overstretch */}
              <view flexDirection="row" width={144} height={178} marginRight={12} alignItems="center" justifyContent="space-between">
                {/* Brightness Capsule */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  width={66 - Math.abs(s.brightOver) * 6}
                  height={166 + Math.abs(s.brightOver) * 10}
                  borderRadius={26}
                  glassBlurRadius={cardBlur}
                  glassTint={isLight ? 'rgba(255,255,255,0.44)' : 'rgba(24,28,44,0.46)'}
                  bevelWidth={16}
                  refractStrength={16}
                  rimIntensity={1.1}
                  materialFlags={activeMatFlags}
                  clipToBounds={true}
                  justifyContent="flex-end"
                  alignItems="center"
                  touchAreaExtensionLeft={4}
                  touchAreaExtensionRight={4}
                  onTouchStart={app.onBrightTouchStart}
                  onDrag={app.onBrightDrag}
                  onTouchEnd={app.onBrightTouchEnd}
                >
                  <view
                    width="100%"
                    height={Math.max(14, 166 * s.brightVal)}
                    backgroundColor="rgba(255,255,255,0.88)"
                  />
                  <label
                    position="absolute"
                    bottom={12}
                    value="☀"
                    font={systemBoldFont(20)}
                    textAlign="center"
                    color={s.brightVal > 0.25 ? '#1C1C1E' : '#FFFFFF'}
                    width={32}
                    height={24}
                  />
                </custom-view>
                {/* Volume Capsule */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  width={66 - Math.abs(s.volOver) * 6}
                  height={166 + Math.abs(s.volOver) * 10}
                  borderRadius={26}
                  glassBlurRadius={cardBlur}
                  glassTint={isLight ? 'rgba(255,255,255,0.44)' : 'rgba(24,28,44,0.46)'}
                  bevelWidth={16}
                  refractStrength={16}
                  rimIntensity={1.1}
                  materialFlags={activeMatFlags}
                  clipToBounds={true}
                  justifyContent="flex-end"
                  alignItems="center"
                  touchAreaExtensionLeft={4}
                  touchAreaExtensionRight={4}
                  onTouchStart={app.onVolTouchStart}
                  onDrag={app.onVolDrag}
                  onTouchEnd={app.onVolTouchEnd}
                >
                  <view
                    width="100%"
                    height={Math.max(14, 166 * s.volVal)}
                    backgroundColor="rgba(10,132,255,0.82)"
                  />
                  <label
                    position="absolute"
                    bottom={12}
                    value="♪"
                    font={systemBoldFont(20)}
                    textAlign="center"
                    color="#FFFFFF"
                    width={32}
                    height={24}
                  />
                </custom-view>
              </view>

              {/* Right: Apple SwiftUI.View.refreshable Pull-to-Refresh Liquid Droplet Bridge (L9542) */}
              <view
                flexGrow={1}
                height={178}
                flexDirection="column"
                alignItems="center"
                onTouchStart={app.onPtrTouchStart}
                onDrag={app.onPtrDrag}
                onTouchEnd={app.onPtrTouchEnd}
              >
                {/* Top Anchor Bar (mergeGroup=3) */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  width="100%"
                  height={34}
                  borderRadius={17}
                  glassBlurRadius={1.2}
                  glassTint={cardTint}
                  bevelWidth={12}
                  refractStrength={14}
                  mergeGroup={3}
                  materialFlags={activeMatFlags}
                  justifyContent="center"
                  alignItems="center"
                >
                  <label value={s.ptrRefreshing ? '⟳ 液态水滴刷新中…' : `refreshable · 已刷新 ${s.ptrCount} 次`} font={systemBoldFont(11)} textAlign="center" color={primaryText} width={170} height={16} />
                </custom-view>
                {/* Hanging Liquid Droplet (mergeGroup=3) — pulls apart when ptrPullY > 38 */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  top={28}
                  translationY={s.ptrPullY * 0.72}
                  width={s.ptrRefreshing ? 36 : 30}
                  height={s.ptrRefreshing ? 36 : 30}
                  borderRadius={18}
                  glassBlurRadius={0.6}
                  glassTint={s.ptrRefreshing ? 'rgba(48,209,88,0.62)' : 'rgba(10,132,255,0.58)'}
                  bevelWidth={12}
                  refractStrength={20}
                  mergeGroup={3}
                  justifyContent="center"
                  alignItems="center"
                >
                  <label value={s.ptrRefreshing ? '✓' : '↓'} font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={20} height={18} />
                </custom-view>
                {/* Draggable Content Card below */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  top={76}
                  translationY={s.ptrPullY * 0.45}
                  width="100%"
                  height={98}
                  borderRadius={22}
                  glassBlurRadius={cardBlur}
                  glassTint={cardTint}
                  bevelWidth={16}
                  refractStrength={liveRefract}
                  materialFlags={activeMatFlags}
                  flexDirection="column"
                  justifyContent="center"
                  alignItems="center"
                  padding={10}
                  onTap={app.triggerRefreshDemo}
                >
                  <label value="下拉水滴拉断刷新" font={systemBoldFont(13)} textAlign="center" color={primaryText} width={156} height={18} marginBottom={4} />
                  <label value="向下拖拽或点击演示液桥" font={systemFont(10)} textAlign="center" color={subText} width={156} height={14} marginBottom={8} />
                  <view width={86} height={24} borderRadius={12} backgroundColor="rgba(10,132,255,0.28)" justifyContent="center" alignItems="center">
                    <label value={s.ptrRefreshing ? '加载中…' : '↓ 下拉演示'} font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={76} height={15} />
                  </view>
                </custom-view>
              </view>
            </view>

            {/* R. iMessage / Social Emoji Reaction Pill (Glass.interactive() L5792) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={118}
              marginBottom={14}
              borderRadius={26}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={18}
              refractStrength={liveRefract}
              rimIntensity={1.0}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={20} marginBottom={12}>
                <label value="Emoji Reaction · 表情回应条" font={systemBoldFont(14)} color={primaryText} width={210} height={18} />
                <label value={`${REACTION_EMOJIS[s.reactionIdx].icon} ${REACTION_EMOJIS[s.reactionIdx].name}`} font={systemBoldFont(12)} textAlign="right" color={REACTION_EMOJIS[s.reactionIdx].color} width={80} height={18} />
              </view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                width="100%"
                height={54}
                borderRadius={27}
                glassBlurRadius={1.4}
                glassTint={isLight ? 'rgba(255,255,255,0.62)' : 'rgba(24,28,44,0.52)'}
                bevelWidth={14}
                refractStrength={16}
                rimIntensity={1.2}
                flexDirection="row"
                alignItems="center"
                justifyContent="space-between"
                paddingLeft={10}
                paddingRight={10}
                onTouchStart={app.onReactionTouch}
                onDrag={app.onReactionDrag}
                onTouchEnd={app.onReactionTouchEnd}
              >
                {REACTION_EMOJIS.forEach((em, ei) => {
                  const sel = s.reactionIdx === ei;
                  <custom-view
                    iosClass="LiquidGlassView"
                    androidClass="LiquidGlassView"
                    macosClass="LiquidGlassView"
                    width={sel ? 44 : 36}
                    height={sel ? 44 : 36}
                    borderRadius={sel ? 22 : 18}
                    glassBlurRadius={sel ? 0.6 : 0.2}
                    glassTint={sel ? 'rgba(255,255,255,0.34)' : 'rgba(0,0,0,0)'}
                    bevelWidth={sel ? 10 : 0}
                    refractStrength={sel ? 14 : 0}
                    springDuration={0.30}
                    springBounce={0.38}
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.animateSpring({ reactionIdx: ei }, 440, 24)}
                  >
                    <label value={em.icon} font={systemBoldFont(sel ? 22 : 18)} textAlign="center" color="#FFFFFF" width={34} height={28} />
                  </custom-view>;
                })}
              </custom-view>
            </custom-view>

            {/* S. Apple SwiftUI.TabView(.page) Carousel + Liquid PageControl (L10830) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={154}
              borderRadius={26}
              glassBlurRadius={cardBlur}
              glassTint={CAROUSEL_SLIDES[s.carouselPage].tint}
              bevelWidth={20}
              refractStrength={18}
              rimIntensity={1.15}
              materialFlags={activeMatFlags}
              springDuration={0.40}
              springBounce={0.20}
              flexDirection="column"
              justifyContent="space-between"
              padding={16}
              translationX={s.carouselDragX}
              onDrag={app.onCarouselDrag}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24}>
                <view width={66} height={22} borderRadius={11} backgroundColor="rgba(255,255,255,0.24)" justifyContent="center" alignItems="center">
                  <label value={CAROUSEL_SLIDES[s.carouselPage].badge} font={systemBoldFont(10)} textAlign="center" color="#FFFFFF" width={58} height={14} />
                </view>
                <label value={`PageTabViewStyle · ${s.carouselPage + 1} / 3`} font={systemFont(11)} textAlign="right" color="rgba(255,255,255,0.86)" width={150} height={16} />
              </view>
              <view flexDirection="column" height={50} justifyContent="center">
                <label value={CAROUSEL_SLIDES[s.carouselPage].title} font={systemBoldFont(17)} color="#FFFFFF" height={24} marginBottom={4} />
                <label value={CAROUSEL_SLIDES[s.carouselPage].sub} font={systemFont(12)} color="rgba(255,255,255,0.88)" height={18} />
              </view>
              {/* Liquid Morphing PageControl Dots + Prev/Next */}
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={26}>
                <view width={56} height={24} borderRadius={12} backgroundColor="rgba(0,0,0,0.20)" justifyContent="center" alignItems="center" onTap={() => app.animateSpring({ carouselPage: (s.carouselPage + 2) % 3, carouselDragX: 0 }, 380, 28)}>
                  <label value="‹ 上页" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={48} height={15} />
                </view>
                <view flexDirection="row" alignItems="center" height={16}>
                  {[0, 1, 2].forEach(pi => {
                    <custom-view
                      iosClass="ValdiGlassView"
                      androidClass="ValdiGlassView"
                      macosClass="ValdiGlassView"
                      width={s.carouselPage === pi ? 28 : 8}
                      height={8}
                      borderRadius={4}
                      marginRight={pi < 2 ? 6 : 0}
                      backgroundColor={s.carouselPage === pi ? '#FFFFFF' : 'rgba(255,255,255,0.40)'}
                      onTap={() => app.animateSpring({ carouselPage: pi, carouselDragX: 0 }, 380, 28)}
                    />;
                  })}
                </view>
                <view width={56} height={24} borderRadius={12} backgroundColor="rgba(0,0,0,0.20)" justifyContent="center" alignItems="center" onTap={() => app.animateSpring({ carouselPage: (s.carouselPage + 1) % 3, carouselDragX: 0 }, 380, 28)}>
                  <label value="下页 ›" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={48} height={15} />
                </view>
              </view>
            </custom-view>

            {/* T. Apple SwiftUI.TextField / SecureField Liquid Input Pill (L5395, L17344) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={50}
              marginTop={10}
              borderRadius={25}
              glassBlurRadius={cardBlur}
              glassTint={s.inputFocused ? 'rgba(10,132,255,0.26)' : cardTint}
              bevelWidth={s.inputFocused ? 16 : 12}
              refractStrength={s.inputFocused ? 18 : 12}
              rimIntensity={s.inputFocused ? 1.45 : 0.95}
              edrSpecularGain={s.inputFocused ? 2.1 : 1.4}
              materialFlags={activeMatFlags}
              flexDirection="row"
              alignItems="center"
              paddingLeft={14}
              paddingRight={10}
              onTap={() => app.setState({ inputFocused: !s.inputFocused, inputText: s.inputText ? s.inputText : 'Valdi Glass 26' })}
            >
              <label value={s.inputSecure ? '🔒' : '✎'} font={systemBoldFont(14)} color={s.inputFocused ? '#0A84FF' : subText} width={22} height={18} marginRight={6} />
              <label
                value={s.inputText ? (s.inputSecure ? '••••••••••••' : s.inputText) : '点击输入 · TextField / SecureField'}
                font={s.inputText ? systemBoldFont(13) : systemFont(12)}
                color={s.inputText ? primaryText : subText}
                flexGrow={1}
                height={18}
              />
              <view
                width={42}
                height={28}
                borderRadius={14}
                backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)'}
                justifyContent="center"
                alignItems="center"
                marginRight={6}
                onTap={() => app.setState({ inputSecure: !s.inputSecure })}
              >
                <label value={s.inputSecure ? '明文' : '密文'} font={systemBoldFont(10)} textAlign="center" color={primaryText} width={36} height={14} />
              </view>
              <view
                width={28}
                height={28}
                borderRadius={14}
                backgroundColor="rgba(255,59,48,0.24)"
                justifyContent="center"
                alignItems="center"
                onTap={() => app.animateSpring({ inputText: '', inputFocused: false, undoToastOpen: true, undoToastMsg: '已清空输入框内容' }, 380, 26)}
              >
                <label value="×" font={systemBoldFont(15)} textAlign="center" color="#FFFFFF" width={20} height={18} />
              </view>
            </custom-view>

            {/* U. Dual-Thumb Range Slider (Price / Trim Interval) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={82}
              marginTop={10}
              borderRadius={24}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={16}
              refractStrength={liveRefract}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={18} marginBottom={10}>
                <label value="Range Slider · 双滑块区间" font={systemBoldFont(13)} color={primaryText} width={180} height={18} />
                <label
                  value={`¥${Math.round(s.rangeMin * 1000)} — ¥${Math.round(s.rangeMax * 1000)}`}
                  font={systemBoldFont(13)}
                  textAlign="right"
                  color="#0A84FF"
                  width={120}
                  height={18}
                />
              </view>
              <view
                width={296}
                height={34}
                alignSelf="center"
                justifyContent="center"
                touchAreaExtensionTop={10}
                touchAreaExtensionBottom={10}
                touchAreaExtensionLeft={12}
                touchAreaExtensionRight={12}
                onTouchStart={app.onRangeTouchStart}
                onDrag={app.onRangeDrag}
                onTouchEnd={app.onRangeTouchEnd}
              >
                <view width={296} height={8} borderRadius={4} backgroundColor={isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.22)'} />
                <custom-view
                  iosClass="ValdiGlassView"
                  androidClass="ValdiGlassView"
                  macosClass="ValdiGlassView"
                  position="absolute"
                  left={296 * s.rangeMin}
                  top={13}
                  width={Math.max(12, 296 * (s.rangeMax - s.rangeMin))}
                  height={8}
                  borderRadius={4}
                  backgroundColor="#0A84FF"
                  backgroundColorEnd="#30D158"
                  gradAngle={0}
                />
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  left={0}
                  top={s.rangeActiveThumb === 1 ? 1 : 3}
                  translationX={Math.max(0, Math.min(268, 296 * s.rangeMin - (s.rangeActiveThumb === 1 ? 17 : 14)))}
                  width={s.rangeActiveThumb === 1 ? 34 : 28}
                  height={s.rangeActiveThumb === 1 ? 32 : 28}
                  borderRadius={16}
                  glassBlurRadius={s.rangeActiveThumb === 1 ? 0.1 : 0.45}
                  glassTint={s.rangeActiveThumb === 1 ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.88)'}
                  bevelWidth={10}
                  refractStrength={s.rangeActiveThumb === 1 ? 24 : 10}
                />
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  left={0}
                  top={s.rangeActiveThumb === 2 ? 1 : 3}
                  translationX={Math.max(0, Math.min(268, 296 * s.rangeMax - (s.rangeActiveThumb === 2 ? 17 : 14)))}
                  width={s.rangeActiveThumb === 2 ? 34 : 28}
                  height={s.rangeActiveThumb === 2 ? 32 : 28}
                  borderRadius={16}
                  glassBlurRadius={s.rangeActiveThumb === 2 ? 0.1 : 0.45}
                  glassTint={s.rangeActiveThumb === 2 ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.88)'}
                  bevelWidth={10}
                  refractStrength={s.rangeActiveThumb === 2 ? 24 : 10}
                />
              </view>
            </custom-view>
          </view>

}
