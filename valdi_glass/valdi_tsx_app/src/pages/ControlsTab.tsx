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

export function renderControlsTab(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint, mergeLabel,
    segTrackW, segItemW, segIndicatorW, segIndicatorH, segIndicatorX, segIndicatorY,
    sliderTrackW, sliderFillW, liveRefract, activeMatFlags, cardBlur,
    starSize, starPad, activeMergeGap, sheetH, sheetBottom, sheetProgress,
  } = t;
          <view flexDirection="column" width="100%">
            {/* A. Apple scrollEdgeEffectStyle (VariableBlurView progressive blur banner) */}
            <custom-view
              iosClass="ValdiVariableBlurView"
              androidClass="ValdiVariableBlurView"
              macosClass="ValdiVariableBlurView"
              width="100%"
              height={46}
              borderRadius={16}
              varBlurMaxLod={2.2}
              marginBottom={12}
              justifyContent="center"
              alignItems="center"
            >
              <label
                value="scrollEdgeEffectStyle · 4-Tap 渐进模糊边缘"
                font={systemBoldFont(12)}
                textAlign="center"
                color={primaryText}
                width={320}
                height={18}
              />
            </custom-view>

            {/* B. Apple GlassButtonStyle (.glass) & GlassProminentButtonStyle (.glassProminent) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={138}
              marginBottom={14}
              borderRadius={26}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={11}
              refractStrength={liveRefract}
              rimIntensity={0.82}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.14}
              flexDirection="column"
              padding={16}
            >
              <label value="GlassButtonStyle · .glass / .glassProminent" font={systemBoldFont(14)} color={primaryText} height={20} marginBottom={4} />
              <label value={s.actionToast} font={systemFont(11)} color={subText} height={16} marginBottom={14} />
              <view flexDirection="row" alignItems="center" height={48}>
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  flexGrow={1}
                  height={s.glassBtnPress ? 44 : 48}
                  marginRight={10}
                  borderRadius={24}
                  glassBlurRadius={1.1}
                  glassTint={isLight ? 'rgba(255,255,255,0.56)' : 'rgba(255,255,255,0.16)'}
                  bevelWidth={8}
                  refractStrength={s.glassBtnPress ? 18 : 8}
                  rimIntensity={0.82}
                  edrSpecularGain={s.glassBtnPress ? 2.6 : 1.35}
                  materialFlags={activeMatFlags}
                  springDuration={0.32}
                  springBounce={0.25}
                  justifyContent="center"
                  alignItems="center"
                  onTouchStart={() => app.animateSpring({ glassBtnPress: true }, 440, 26)}
                  onTouchEnd={() => app.animateSpring({ glassBtnPress: false }, 360, 22)}
                  onTap={() => app.setState({ actionToast: '已触发 .glass 轻盈液态按钮！' })}
                >
                  <label value=".glass 按钮" font={systemBoldFont(14)} textAlign="center" color={primaryText} width={120} height={20} />
                </custom-view>
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  flexGrow={1}
                  height={s.prominentPress ? 44 : 48}
                  borderRadius={24}
                  glassBlurRadius={1.0}
                  glassTint="rgba(10,132,255,0.52)"
                  bevelWidth={8}
                  refractStrength={s.prominentPress ? 20 : 9}
                  rimIntensity={0.85}
                  edrSpecularGain={s.prominentPress ? 2.7 : 1.45}
                  materialFlags={activeMatFlags}
                  springDuration={0.32}
                  springBounce={0.25}
                  justifyContent="center"
                  alignItems="center"
                  onTouchStart={() => app.animateSpring({ prominentPress: true }, 440, 26)}
                  onTouchEnd={() => app.animateSpring({ prominentPress: false }, 360, 22)}
                  onTap={() => app.setState({ actionToast: '已触发 .glassProminent 高亮主按钮！' })}
                >
                  <label value=".glassProminent" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={140} height={20} />
                </custom-view>
              </view>
            </custom-view>

            {/* C. Apple glassEffectID / glassEffectTransition.matchedGeometry Morphing Action Capsule */}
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
              bevelWidth={11}
              refractStrength={liveRefract}
              rimIntensity={0.82}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.14}
              flexDirection="column"
              padding={16}
            >
              <label value="glassEffectID · 灵动变形胶囊 (Icon ↔ Toolbar)" font={systemBoldFont(14)} color={primaryText} height={20} marginBottom={4} />
              <label value="点击左侧圆形按钮，C++ AppleSpring 丝滑展开为工具栏" font={systemFont(11)} color={subText} height={16} marginBottom={14} />
              <view flexDirection="row" alignItems="center" height={56}>
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  width={s.toolbarExpanded ? 290 : 54}
                  height={54}
                  borderRadius={27}
                  glassBlurRadius={1.0}
                  glassTint={isLight ? 'rgba(255,255,255,0.55)' : 'rgba(255,255,255,0.22)'}
                  bevelWidth={16}
                  refractStrength={16}
                  edrSpecularGain={s.toolbarExpanded ? 1.85 : 1.5}
                  materialFlags={activeMatFlags}
                  springDuration={0.44}
                  springBounce={0.26}
                  flexDirection="row"
                  alignItems="center"
                  paddingLeft={14}
                  paddingRight={14}
                  onTap={() => app.animateSpring({ toolbarExpanded: !s.toolbarExpanded, actionToast: !s.toolbarExpanded ? '灵动胶囊已展开 (matchedGeometry)' : '灵动胶囊已收起' }, 360, 24)}
                >
                  <label value={s.toolbarExpanded ? '×' : '+'} font={systemBoldFont(22)} textAlign="center" color={primaryText} width={26} height={26} />
                  {s.toolbarExpanded ? (
                    <view flexDirection="row" alignItems="center" marginLeft={14} height={40}>
                      <view width={64} height={34} borderRadius={17} backgroundColor="rgba(10,132,255,0.32)" justifyContent="center" alignItems="center" marginRight={8} onTap={() => app.setState({ actionToast: '动作：✦ 极光脉冲' })}>
                        <label value="✦ 极光" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={56} height={16} />
                      </view>
                      <view width={64} height={34} borderRadius={17} backgroundColor="rgba(48,209,88,0.32)" justifyContent="center" alignItems="center" marginRight={8} onTap={() => app.setState({ actionToast: '动作：◎ 隔空投送' })}>
                        <label value="◎ 投送" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={56} height={16} />
                      </view>
                      <view width={64} height={34} borderRadius={17} backgroundColor="rgba(255,159,10,0.36)" justifyContent="center" alignItems="center" onTap={app.onToggleSheet}>
                        <label value="◈ 材质" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={56} height={16} />
                      </view>
                    </view>
                  ) : undefined}
                </custom-view>
              </view>
            </custom-view>

            {/* D. tabBarMinimizeBehavior + Liquid Glass Context Menu Trigger */}
            <view flexDirection="row" height={78} marginBottom={12}>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={78}
                marginRight={10}
                borderRadius={22}
                glassBlurRadius={cardBlur}
                glassTint={cardTint}
                bevelWidth={16}
                refractStrength={14}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={14}
                onTap={() => app.animateSpring({ tabMinimized: !s.tabMinimized, searchExpanded: false }, 380, 28)}
              >
                <label value="Dock 收缩" font={systemBoldFont(14)} color={primaryText} height={20} />
                <label value={s.tabMinimized ? '已最小化 · 点击展开' : 'tabBarMinimize'} font={systemFont(11)} color={subText} height={16} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={78}
                borderRadius={22}
                glassBlurRadius={cardBlur}
                glassTint={s.menuOpen ? 'rgba(10,132,255,0.42)' : cardTint}
                bevelWidth={16}
                refractStrength={s.menuOpen ? 22 : 14}
                edrSpecularGain={s.menuOpen ? 2.1 : 1.5}
                materialFlags={activeMatFlags}
                springDuration={0.34}
                springBounce={0.22}
                flexDirection="column"
                justifyContent="center"
                padding={14}
                onTap={() => app.animateSpring({ menuOpen: !s.menuOpen }, 400, 26)}
              >
                <label value="液态菜单 ▾" font={systemBoldFont(14)} color={primaryText} height={20} />
                <label value="Glass Popover" font={systemFont(11)} color={subText} height={16} />
              </custom-view>
            </view>

            {/* E. Apple TabViewBottomAccessory (Now-Playing Mini Glass Player) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={62}
              borderRadius={31}
              glassBlurRadius={1.35}
              glassTint={isLight ? 'rgba(255,255,255,0.58)' : 'rgba(28,32,48,0.46)'}
              bevelWidth={16}
              refractStrength={16}
              rimIntensity={1.1}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.18}
              flexDirection="row"
              alignItems="center"
              paddingLeft={10}
              paddingRight={12}
            >
              <custom-view
                iosClass="ValdiGlassView"
                androidClass="ValdiGlassView"
                macosClass="ValdiGlassView"
                width={42}
                height={42}
                borderRadius={21}
                backgroundColor="#FF5E62"
                backgroundColorEnd="#FF9966"
                gradAngle={45}
                justifyContent="center"
                alignItems="center"
                marginRight={12}
              >
                <label value="♪" font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={24} height={22} />
              </custom-view>
              <view flexDirection="column" flexGrow={1} height={36} justifyContent="center">
                <label value="Tahoe 26 · Liquid Glass" font={systemBoldFont(13)} color={primaryText} height={18} />
                <label value={s.isPlaying ? '正在播放 · TabViewBottomAccessory' : '已暂停 · 点击右侧继续'} font={systemFont(11)} color={subText} height={15} />
              </view>
              <view
                width={38}
                height={38}
                borderRadius={19}
                backgroundColor={s.isPlaying ? '#0A84FF' : 'rgba(255,255,255,0.22)'}
                justifyContent="center"
                alignItems="center"
                onTap={() => app.setState({ isPlaying: !s.isPlaying, actionToast: !s.isPlaying ? '正在播放：Tahoe 26 Theme' : '播放已暂停' })}
              >
                <label value={s.isPlaying ? '❚❚' : '▶'} font={systemBoldFont(13)} textAlign="center" color="#FFFFFF" width={24} height={16} />
              </view>
            </custom-view>
          </view>

}
