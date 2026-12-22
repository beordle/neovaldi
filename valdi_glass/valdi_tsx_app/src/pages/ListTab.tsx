import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import {
  FILTER_CHIPS,
  SWATCH_COLORS,
  TahoeGlassController,
  ThemeTokens,
} from '../theme/tokens';
import { renderMacListBench } from './MacListBench';

export function renderListTab(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint,
    segTrackW, liveRefract, activeMatFlags, cardBlur,
  } = t;
          <view flexDirection="column" width="100%">
            {/* Mode Switcher: Quiet Apple Tahoe Segmented Glass Pill (zero opaque neon blue blocks!) */}
            <view
              width={segTrackW}
              height={36}
              borderRadius={18}
              backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.08)'}
              flexDirection="row"
              alignItems="center"
              marginBottom={10}
            >
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                position="absolute"
                left={s.listBenchMode ? 180 : 3}
                top={3}
                width={177}
                height={30}
                borderRadius={15}
                glassBlurRadius={0.40}
                glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(255,255,255,0.18)'}
                bevelWidth={6}
                refractStrength={7}
                rimIntensity={0.85}
                springDuration={0.34}
                springBounce={0.15}
              />
              <view
                width={180}
                height={36}
                justifyContent="center"
                alignItems="center"
                onTap={() => app.animateSpring({ listBenchMode: false }, 400, 30)}
              >
                <label value="表单与菜单" font={!s.listBenchMode ? systemBoldFont(12) : systemFont(12)} textAlign="center" color={!s.listBenchMode ? primaryText : subText} width={160} height={16} />
              </view>
              <view
                width={180}
                height={36}
                justifyContent="center"
                alignItems="center"
                onTap={() => app.animateSpring({ listBenchMode: true }, 400, 30)}
              >
                <label value="访达与监视器 (120)" font={s.listBenchMode ? systemBoldFont(12) : systemFont(12)} textAlign="center" color={s.listBenchMode ? primaryText : subText} width={166} height={16} />
              </view>
            </view>

            {s.listBenchMode ? renderMacListBench(app, t) : (
            <view flexDirection="column" width="100%">
            {/* K. Apple SwiftUI.View.swipeActions(edge: .trailing) (L16966) */}
            <view width="100%" height={72} marginBottom={8}>
              {/* Trailing Liquid Glass Action Pills revealed only when swiped */}
              {s.swipeOffset < -2 ? (
                <view
                  position="absolute"
                  right={0}
                  top={4}
                  width={122}
                  height={64}
                  flexDirection="row"
                  alignItems="center"
                  justifyContent="flex-end"
                >
                  <custom-view
                    iosClass="LiquidGlassView"
                    androidClass="LiquidGlassView"
                    macosClass="LiquidGlassView"
                    width={56}
                    height={62}
                    marginRight={6}
                    borderRadius={18}
                    glassBlurRadius={1.2}
                    glassTint="rgba(255,149,0,0.68)"
                    bevelWidth={12}
                    refractStrength={14}
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.animateSpring({ swipePinned: !s.swipePinned, swipeOffset: 0 }, 380, 28)}
                  >
                    <label value={s.swipePinned ? '取消' : '置顶'} font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={18} />
                  </custom-view>
                  <custom-view
                    iosClass="LiquidGlassView"
                    androidClass="LiquidGlassView"
                    macosClass="LiquidGlassView"
                    width={56}
                    height={62}
                    borderRadius={18}
                    glassBlurRadius={1.2}
                    glassTint="rgba(255,69,58,0.68)"
                    bevelWidth={12}
                    refractStrength={14}
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.animateSpring({ swipeOffset: 0, undoToastOpen: true, undoToastMsg: '已归档 1 条消息' }, 380, 26)}
                  >
                    <label value="归档" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={18} />
                  </custom-view>
                </view>
              ) : undefined}
              {/* Foreground Swipeable Liquid Glass Row */}
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                position="absolute"
                left={0}
                top={0}
                translationX={s.swipeOffset}
                width="100%"
                height={72}
                borderRadius={22}
                glassBlurRadius={cardBlur}
                glassTint={cardTint}
                bevelWidth={18}
                refractStrength={liveRefract}
                rimIntensity={1.0}
                materialFlags={activeMatFlags}
                flexDirection="row"
                alignItems="center"
                paddingLeft={16}
                paddingRight={14}
                onTouchStart={app.onSwipeTouchStart}
                onDrag={app.onSwipeDrag}
                onTouchEnd={app.onSwipeTouchEnd}
              >
                <view
                  width={42}
                  height={42}
                  borderRadius={21}
                  backgroundColor={s.swipePinned ? '#FF9500' : SWATCH_COLORS[s.colorIdx].hex}
                  justifyContent="center"
                  alignItems="center"
                  marginRight={12}
                >
                  <label value={s.swipePinned ? '★' : '✉'} font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={26} height={22} />
                </view>
                <view flexDirection="column" flexGrow={1} height={44} justifyContent="center">
                  <label
                    value={s.swipePinned ? '★ 已置顶 · swipeActions 列表行' : 'SwiftUI.swipeActions 列表行'}
                    font={systemBoldFont(14)}
                    color={primaryText}
                    height={20}
                  />
                  <label value="向左滑动露出「置顶 / 归档」液态胶囊" font={systemFont(11)} color={subText} height={16} />
                </view>
                <view
                  width={56}
                  height={28}
                  borderRadius={14}
                  backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)'}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.animateSpring({ swipeOffset: s.swipeOffset < -40 ? 0 : -128 }, 380, 26)}
                >
                  <label value={s.swipeOffset < -40 ? '收起' : '← 滑'} font={systemBoldFont(11)} textAlign="center" color={primaryText} width={48} height={16} />
                </view>
              </custom-view>
            </view>

            {/* L. Apple SwiftUI.DisclosureGroup Accordion Card (L14475) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={s.disclosureOpen ? 138 : 56}
              marginBottom={8}
              borderRadius={22}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={18}
              refractStrength={liveRefract}
              rimIntensity={0.95}
              materialFlags={activeMatFlags}
              springDuration={0.42}
              springBounce={0.20}
              flexDirection="column"
              padding={16}
              clipToBounds={true}
            >
              <view
                flexDirection="row"
                alignItems="center"
                justifyContent="space-between"
                height={32}
                onTap={() => app.animateSpring({ disclosureOpen: !s.disclosureOpen }, 360, 26)}
              >
                <view flexDirection="column" width={240} height={32} justifyContent="center">
                  <label value="DisclosureGroup · 折叠面板" font={systemBoldFont(14)} color={primaryText} height={19} />
                  <label value={s.disclosureOpen ? '点击收起光学高级参数' : '点击弹簧展开内部选项'} font={systemFont(10)} color={subText} height={14} />
                </view>
                <view
                  width={32}
                  height={32}
                  borderRadius={16}
                  backgroundColor={isLight ? 'rgba(0,0,0,0.07)' : 'rgba(255,255,255,0.16)'}
                  justifyContent="center"
                  alignItems="center"
                >
                  <label value={s.disclosureOpen ? '⌄' : '›'} font={systemBoldFont(18)} textAlign="center" color={primaryText} width={20} height={22} />
                </view>
              </view>
              {s.disclosureOpen ? (
                <view flexDirection="column" marginTop={12}>
                  <view flexDirection="row" justifyContent="space-between" alignItems="center" height={34} borderRadius={12} backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'} paddingLeft={12} paddingRight={12} marginBottom={6}>
                    <label value="光学色散折射" font={systemFont(12)} color={subText} width={120} height={16} />
                    <label value="开启 · 3 通道微偏" font={systemBoldFont(12)} textAlign="right" color="#30D158" width={140} height={16} />
                  </view>
                  <view flexDirection="row" justifyContent="space-between" alignItems="center" height={34} borderRadius={12} backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'} paddingLeft={12} paddingRight={12}>
                    <label value="TBDR 脏矩形裁剪" font={systemFont(12)} color={subText} width={120} height={16} />
                    <label value="Vulkan 1.1 · 0 降级" font={systemBoldFont(12)} textAlign="right" color="#5AC8FA" width={140} height={16} />
                  </view>
                </view>
              ) : undefined}
            </custom-view>

            {/* M. Apple SwiftUI.ColorPicker Liquid Spectrum Swatches (L24758) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={92}
              marginBottom={8}
              borderRadius={22}
              glassBlurRadius={cardBlur}
              glassTint={cardTint}
              bevelWidth={18}
              refractStrength={liveRefract}
              rimIntensity={0.95}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={10}>
                <label value="ColorPicker · 液态调色盘" font={systemBoldFont(14)} color={primaryText} width={190} height={19} />
                <label value={SWATCH_COLORS[s.colorIdx].name} font={systemBoldFont(13)} textAlign="right" color={SWATCH_COLORS[s.colorIdx].hex} width={80} height={18} />
              </view>
              <view flexDirection="row" alignItems="center" justifyContent="space-between" height={42}>
                {SWATCH_COLORS.forEach((sw, si) => {
                  <view
                    width={40}
                    height={40}
                    borderRadius={20}
                    backgroundColor={s.colorIdx === si ? 'rgba(255,255,255,0.92)' : 'rgba(0,0,0,0)'}
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.setState({ colorIdx: si })}
                  >
                    <view
                      width={s.colorIdx === si ? 32 : 34}
                      height={s.colorIdx === si ? 32 : 34}
                      borderRadius={17}
                      backgroundColor={sw.hex}
                    />
                  </view>;
                })}
              </view>
            </custom-view>

            {/* N. Apple SwiftUI.ProgressView Live Tinted Liquid Capsule (L4043) */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="100%"
              height={94}
              marginBottom={8}
              borderRadius={22}
              glassBlurRadius={cardBlur}
              glassTint={s.progressVal >= 0.99 ? 'rgba(48,209,88,0.34)' : SWATCH_COLORS[s.colorIdx].tint}
              bevelWidth={18}
              refractStrength={liveRefract}
              rimIntensity={1.05}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={32} marginBottom={12}>
                <view flexDirection="column" width={180} height={32}>
                  <label value="ProgressView · 液态进度" font={systemBoldFont(14)} color="#FFFFFF" height={18} />
                  <label value={s.progressVal >= 0.99 ? '着色器管线已就绪 ✓' : `实时同步主色 · ${Math.round(s.progressVal * 100)}%`} font={systemFont(11)} color="rgba(255,255,255,0.88)" height={14} />
                </view>
                <view flexDirection="row" alignItems="center" height={30}>
                  <view
                    width={54}
                    height={28}
                    borderRadius={14}
                    backgroundColor="rgba(255,255,255,0.24)"
                    justifyContent="center"
                    alignItems="center"
                    marginRight={6}
                    onTap={() => app.animateSpring({ progressVal: Math.min(1, s.progressVal + 0.25) }, 360, 26)}
                  >
                    <label value="+25%" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={46} height={16} />
                  </view>
                  <view
                    width={46}
                    height={28}
                    borderRadius={14}
                    backgroundColor="rgba(0,0,0,0.22)"
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.animateSpring({ progressVal: 0.2 }, 360, 26)}
                  >
                    <label value="重置" font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={38} height={16} />
                  </view>
                </view>
              </view>
              <view width="100%" height={12} borderRadius={6} backgroundColor="rgba(0,0,0,0.22)">
                <custom-view
                  iosClass="ValdiGlassView"
                  androidClass="ValdiGlassView"
                  macosClass="ValdiGlassView"
                  width={Math.max(14, Math.round(316 * s.progressVal))}
                  height={12}
                  borderRadius={6}
                  backgroundColor="#FFFFFF"
                  backgroundColorEnd={s.progressVal >= 0.99 ? '#30D158' : SWATCH_COLORS[s.colorIdx].hex}
                  gradAngle={0}
                  springDuration={0.38}
                  springBounce={0.22}
                />
              </view>
            </custom-view>

            {/* O. Apple SwiftUI.ButtonToggleStyle Multi-Select Filter Chips (L1185) */}
            <view flexDirection="row" height={42} marginBottom={10}>
              {FILTER_CHIPS.forEach((chip, ci) => {
                const active = ((s.chipMask >> ci) & 1) === 1;
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  flexGrow={1}
                  height={42}
                  marginRight={ci < 3 ? 8 : 0}
                  borderRadius={21}
                  glassBlurRadius={1.2}
                  glassTint={active ? SWATCH_COLORS[s.colorIdx].tint : cardTint}
                  bevelWidth={12}
                  refractStrength={active ? 16 : 10}
                  rimIntensity={active ? 1.25 : 0.85}
                  materialFlags={activeMatFlags}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.setState({ chipMask: s.chipMask ^ (1 << ci) })}
                >
                  <label value={active ? `✓ ${chip}` : chip} font={active ? systemBoldFont(12) : systemFont(12)} textAlign="center" color={active ? '#FFFFFF' : primaryText} width={68} height={18} />
                </custom-view>;
              })}
            </view>

            {/* P. Triggers for Graphical DatePicker (L20263) & Pull-Down Menu + Badge (L7307 / L21390) */}
            <view flexDirection="row" height={66}>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={66}
                marginRight={10}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint={cardTint}
                bevelWidth={14}
                refractStrength={14}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={12}
                onTap={() => app.setState({ datePickerOpen: true })}
              >
                <label value="DatePicker · 日历" font={systemBoldFont(13)} color={primaryText} height={18} />
                <label value={`2026年12月${s.selectedDay}日 ⌄`} font={systemFont(11)} color="#0A84FF" height={15} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                flexGrow={1}
                height={66}
                borderRadius={20}
                glassBlurRadius={cardBlur}
                glassTint={cardTint}
                bevelWidth={14}
                refractStrength={14}
                materialFlags={activeMatFlags}
                flexDirection="column"
                justifyContent="center"
                padding={12}
                onTap={() => app.setState({ pullMenuOpen: true })}
              >
                <label value="Menu · 下拉菜单" font={systemBoldFont(13)} color={primaryText} height={18} />
                <label value={`${s.menuChoice} ⌄`} font={systemFont(11)} color={subText} height={15} />
                {s.badgeCount > 0 ? (
                  <view
                    position="absolute"
                    right={10}
                    top={10}
                    width={22}
                    height={22}
                    borderRadius={11}
                    backgroundColor="#FF3B30"
                    justifyContent="center"
                    alignItems="center"
                  >
                    <label value={`${s.badgeCount}`} font={systemBoldFont(11)} textAlign="center" color="#FFFFFF" width={18} height={14} />
                  </view>
                ) : undefined}
              </custom-view>
            </view>
            </view>
            )}
          </view>;
}
