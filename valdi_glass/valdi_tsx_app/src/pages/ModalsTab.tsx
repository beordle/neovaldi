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

export function renderModalsTab(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint, mergeLabel,
    segTrackW, segItemW, segIndicatorW, segIndicatorH, segIndicatorX, segIndicatorY,
    sliderTrackW, sliderFillW, liveRefract, activeMatFlags, cardBlur,
    starSize, starPad, activeMergeGap, sheetH, sheetBottom, sheetProgress,
  } = t;
          <view flexDirection="column" width="100%">
            {/* F. Apple SwiftUI.Slider with iOS 26 Magnifying Clear-Glass Loupe Thumb */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={146}
              marginBottom={14}
              borderRadius={26}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={20}
              refractStrength={liveRefract}
              rimIntensity={0.95}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.14}
              flexDirection="column"
              padding={16}
            >
              <view flexDirection="row" alignItems="center" justifyContent="space-between" height={22} marginBottom={4}>
                <label value="SwiftUI.Slider · 放大镜水滴滑块" font={systemBoldFont(14)} color={primaryText} width={220} height={20} />
                <label value={`${Math.round(s.loupePos * 100)}%`} font={systemBoldFont(14)} textAlign="right" color="#0A84FF" width={60} height={20} />
              </view>
              <label value="按住滑块左右拖动，拇指瞬间膨胀为透明折射水滴" font={systemFont(11)} color={subText} height={16} marginBottom={18} />
              <view
                width={296}
                height={44}
                alignSelf="center"
                justifyContent="center"
                touchAreaExtensionTop={8}
                touchAreaExtensionBottom={8}
                touchAreaExtensionLeft={12}
                touchAreaExtensionRight={12}
                onTouchStart={app.onLoupeTouchStart}
                onTap={app.onLoupeTap}
                onDrag={app.onLoupeDrag}
                onTouchEnd={app.onLoupeTouchEnd}
              >
                {/* Track + Subpixel Fill */}
                <view width={296} height={8} borderRadius={4} backgroundColor={isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.22)'}>
                  <custom-view
                    iosClass="ValdiGlassView"
                    androidClass="ValdiGlassView"
                    macosClass="ValdiGlassView"
                    width={Math.max(8, 296 * s.loupePos)}
                    height={8}
                    borderRadius={4}
                    backgroundColor="#0A84FF"
                    backgroundColorEnd="#5AC8FA"
                    gradAngle={0}
                  />
                </view>
                {/* 5 Detent Ticks */}
                {[0, 1, 2, 3, 4].forEach(ti => {
                  <view
                    position="absolute"
                    left={ti * 72 + 2}
                    top={18}
                    width={4}
                    height={8}
                    borderRadius={2}
                    backgroundColor="rgba(255,255,255,0.55)"
                  />;
                })}
                {/* iOS 26 Magnifying Liquid Glass Loupe Thumb: translationX for 0ms zero-layout subpixel finger lock, decoupled from droplet inflation! */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  left={0}
                  top={s.loupeDragging ? 3 : 8}
                  translationX={Math.max(0, Math.min(296 - (s.loupeDragging ? 52 : 34), 296 * s.loupePos - (s.loupeDragging ? 26 : 17)))}
                  width={s.loupeDragging ? 52 : 34}
                  height={s.loupeDragging ? 38 : 28}
                  borderRadius={s.loupeDragging ? 19 : 14}
                  glassBlurRadius={s.loupeDragging ? 0.06 : 0.45}
                  glassTint={s.loupeDragging ? 'rgba(255,255,255,0.12)' : 'rgba(255,255,255,0.82)'}
                  bevelWidth={s.loupeDragging ? 16 : 8}
                  refractStrength={s.loupeDragging ? 28 : 10}
                  rimIntensity={s.loupeDragging ? 1.55 : 1.0}
                  edrSpecularGain={s.loupeDragging ? 2.75 : 1.45}
                />
              </view>
            </custom-view>

            {/* G. Apple SwiftUI.Stepper + SwiftUI.Gauge */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={118}
              marginBottom={12}
              borderRadius={24}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={20}
              refractStrength={liveRefract}
              rimIntensity={0.95}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.14}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" alignItems="center" justifyContent="space-between" height={40} marginBottom={12}>
                <view flexDirection="column" width={180} height={38}>
                  <label value="Stepper + Gauge" font={systemBoldFont(15)} color={primaryText} height={20} />
                  <label value={`玻璃折射等级：${s.stepperVal} / 10`} font={systemFont(11)} color={subText} height={16} />
                </view>
                {/* Connected Glass Stepper Pill */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  width={108}
                  height={38}
                  borderRadius={19}
                  glassBlurRadius={1.0}
                  glassTint={isLight ? 'rgba(255,255,255,0.52)' : 'rgba(255,255,255,0.18)'}
                  bevelWidth={12}
                  refractStrength={12}
                  flexDirection="row"
                  alignItems="center"
                >
                  <view width={53} height={38} justifyContent="center" alignItems="center" onTap={() => app.animateSpring({ stepperVal: Math.max(0, s.stepperVal - 1) }, 380, 26)}>
                    <label value="−" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
                  </view>
                  <view width={1} height={20} backgroundColor="rgba(255,255,255,0.28)" />
                  <view width={53} height={38} justifyContent="center" alignItems="center" onTap={() => app.animateSpring({ stepperVal: Math.min(10, s.stepperVal + 1) }, 380, 26)}>
                    <label value="+" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
                  </view>
                </custom-view>
              </view>
              {/* Linear Multi-Stop Gauge */}
              <view width="100%" height={12} borderRadius={6} backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.16)'}>
                <custom-view
                  iosClass="ValdiGlassView"
                  androidClass="ValdiGlassView"
                  macosClass="ValdiGlassView"
                  width={Math.max(12, Math.round(316 * (s.stepperVal / 10)))}
                  height={12}
                  borderRadius={6}
                  backgroundColor="#30D158"
                  backgroundColorEnd="#0A84FF"
                  gradAngle={0}
                  springDuration={0.36}
                  springBounce={0.22}
                />
              </view>
            </custom-view>

            {/* H. Apple SwiftUI.Picker Liquid Glass Wheel Picker (L14540) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={122}
              marginBottom={12}
              borderRadius={24}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={20}
              refractStrength={liveRefract}
              rimIntensity={0.95}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.14}
              flexDirection="row"
              alignItems="center"
              padding={14}
            >
              <view flexDirection="column" width={128} height={90} justifyContent="center" marginRight={10}>
                <label value="Wheel Picker" font={systemBoldFont(15)} color={primaryText} height={20} marginBottom={4} />
                <label value="SwiftUI.Picker 滚轮" font={systemFont(11)} color={subText} height={16} marginBottom={6} />
                <label value="上下拖拽或点击切换" font={systemFont(10)} color="#0A84FF" height={14} />
              </view>
              <view
                flexGrow={1}
                height={96}
                justifyContent="center"
                alignItems="center"
                onTouchStart={app.onPickerTouchStart}
                onDrag={app.onPickerDrag}
              >
                {/* Center Magnifying Glass Selection Band */}
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  position="absolute"
                  left={0}
                  top={31}
                  width="100%"
                  height={34}
                  borderRadius={17}
                  glassBlurRadius={0.65}
                  glassTint={isLight ? 'rgba(255,255,255,0.55)' : 'rgba(255,255,255,0.18)'}
                  bevelWidth={12}
                  refractStrength={16}
                  rimIntensity={1.25}
                  edrSpecularGain={1.65}
                />
                {/* Prev Row */}
                <view
                  width="100%"
                  height={28}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => { if (s.pickerIdx > 0) app.setState({ pickerIdx: s.pickerIdx - 1 }); }}
                >
                  <label
                    value={s.pickerIdx > 0 ? PICKER_MODES[s.pickerIdx - 1] : ''}
                    font={systemFont(11)}
                    textAlign="center"
                    color={isLight ? 'rgba(0,0,0,0.34)' : 'rgba(255,255,255,0.42)'}
                    width={168}
                    height={16}
                  />
                </view>
                {/* Selected Center Row */}
                <view width="100%" height={34} justifyContent="center" alignItems="center">
                  <label
                    value={PICKER_MODES[s.pickerIdx]}
                    font={systemBoldFont(13)}
                    textAlign="center"
                    color={primaryText}
                    width={168}
                    height={18}
                  />
                </view>
                {/* Next Row */}
                <view
                  width="100%"
                  height={28}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => { if (s.pickerIdx < PICKER_MODES.length - 1) app.setState({ pickerIdx: s.pickerIdx + 1 }); }}
                >
                  <label
                    value={s.pickerIdx < PICKER_MODES.length - 1 ? PICKER_MODES[s.pickerIdx + 1] : ''}
                    font={systemFont(11)}
                    textAlign="center"
                    color={isLight ? 'rgba(0,0,0,0.34)' : 'rgba(255,255,255,0.42)'}
                    width={168}
                    height={16}
                  />
                </view>
              </view>
            </custom-view>

            {/* I. Triggers for Glass Alert Modal & Top Dynamic Notification Banner */}
            <view flexDirection="row" height={68} marginBottom={10}>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={68}
                marginRight={10}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint="rgba(10,132,255,0.44)"
                bevelWidth={16}
                refractStrength={16}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={12}
                onTap={() => app.setState({ alertOpen: true })}
              >
                <label value="液态弹窗 Alert" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
                <label value="SwiftUI .alert 模态" font={systemFont(10)} color="rgba(255,255,255,0.85)" height={14} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={68}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint={s.bannerOpen ? 'rgba(48,209,88,0.44)' : cardTint}
                bevelWidth={16}
                refractStrength={16}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={12}
                onTap={() => app.animateSpring({ bannerOpen: !s.bannerOpen }, 360, 26)}
              >
                <label value="顶部灵动横幅" font={systemBoldFont(13)} color={primaryText} height={18} />
                <label value={s.bannerOpen ? '点击收起通知' : 'Dynamic Banner'} font={systemFont(10)} color={subText} height={14} />
              </custom-view>
            </view>

            {/* J. Triggers for confirmationDialog, contextMenu(preview:), and NavigationStack */}
            <view flexDirection="row" height={68}>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={68}
                marginRight={8}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint={cardTint}
                bevelWidth={14}
                refractStrength={14}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={10}
                onTap={() => app.setState({ actionSheetOpen: true })}
              >
                <label value="操作表" font={systemBoldFont(13)} color={primaryText} height={18} />
                <label value="ActionSheet" font={systemFont(10)} color={subText} height={14} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={68}
                marginRight={8}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint="rgba(175,82,222,0.42)"
                bevelWidth={14}
                refractStrength={16}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={10}
                onTap={() => app.setState({ previewMenuOpen: true })}
              >
                <label value="聚焦菜单" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
                <label value="ContextMenu" font={systemFont(10)} color="rgba(255,255,255,0.86)" height={14} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={68}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint="rgba(255,149,0,0.42)"
                bevelWidth={14}
                refractStrength={16}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={10}
                onTap={() => app.animateSpring({ navDetailOpen: true }, 360, 28)}
              >
                <label value="导航推入" font={systemBoldFont(13)} color="#FFFFFF" height={18} />
                <label value="NavStack ›" font={systemFont(10)} color="rgba(255,255,255,0.86)" height={14} />
              </custom-view>
            </view>
          </view>

}
