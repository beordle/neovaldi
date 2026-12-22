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

/**
 * Layer 0 (Background): Apple QuartzCore static/low-frequency wallpaper layer.
 * Cached into immutable 4-Mip `rt_bg_mip_`; only re-renders when `meshPreset` changes!
 */
export function renderBackgroundLayer(meshPreset: 'aurora' | 'midnight' | 'mist'): void {
  <custom-view
    iosClass="ValdiMeshGradientView"
    androidClass="ValdiMeshGradientView"
    macosClass="ValdiMeshGradientView"
    compositorLayer="background"
    position="absolute"
    left={0}
    top={0}
    width="100%"
    height="100%"
    meshPreset={meshPreset}
  />;
}

/**
 * Layer 1 (Content) Shared Chrome: Header + Spring Toggle + Drag-to-Magnify Segmented Pill.
 */
export function renderHeaderAndSegmented(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText,
    segTrackW, segItemW, segIndicatorW, segIndicatorH, segIndicatorX, segIndicatorY,
  } = t;
        {/* 3. Clean Apple HIG Large Title + iOS 26 Capsule Switch */}
        <view flexDirection="row" alignItems="center" justifyContent="space-between" height={40} marginBottom={8}>
          <view flexDirection="column" width={250} height={40} justifyContent="center">
            <label value="Liquid Glass" font={systemBoldFont(22)} color={primaryText} width={250} height={26} />
            <label value="macOS Tahoe · iOS 26 Design" font={systemFont(11)} color={subText} width={250} height={14} />
          </view>

          {/* Tahoe Spring Toggle Switch */}
          <view
            width={52}
            height={30}
            borderRadius={15}
            backgroundColor={s.toggleOn ? '#34C759' : (isLight ? 'rgba(0,0,0,0.12)' : 'rgba(255,255,255,0.20)')}
            onTap={app.onToggleSwitch}
          >
            <custom-view
              iosClass="ValdiGlassView"
              androidClass="ValdiGlassView"
              macosClass="ValdiGlassView"
              position="absolute"
              left={s.toggleOn ? 24 : 2}
              top={2}
              width={26}
              height={26}
              borderRadius={13}
              backgroundColor="#FFFFFF"
              springDuration={0.32}
              springBounce={0.18}
            />
          </view>
        </view>

        {/* 4. Segmented Control with Flush Sheet-Glass Pill (swells into clear droplet only during drag!) */}
        <view
          width={segTrackW}
          height={40}
          borderRadius={20}
          backgroundColor={isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.10)'}
          flexDirection="row"
          alignItems="center"
          marginBottom={10}
          touchAreaExtensionTop={6}
          touchAreaExtensionBottom={6}
          onTouchStart={app.onSegTouchStart}
          onDrag={app.onSegDrag}
          onTouchEnd={app.onSegTouchEnd}
        >
          <custom-view
            iosClass="LiquidGlassView"
            androidClass="LiquidGlassView"
            macosClass="LiquidGlassView"
            position="absolute"
            left={segIndicatorX}
            top={segIndicatorY}
            width={segIndicatorW}
            height={segIndicatorH}
            borderRadius={segIndicatorH * 0.5}
            glassBlurRadius={Math.max(0.08, 0.55 * (1.0 - s.segLift * 0.88))}
            glassTint={isLight ? 'rgba(255,255,255,0.82)' : `rgba(255,255,255,${(0.20 - s.segLift * 0.08).toFixed(2)})`}
            bevelWidth={6 + s.segLift * 8}
            refractStrength={7 + s.segLift * 14}
            rimIntensity={0.82 + s.segLift * 0.45}
            edrSpecularGain={1.35 + s.segLift * 1.20}
          />
          {NAV_ITEMS.forEach((item, idx) => {
            <view
              width={segItemW}
              height={40}
              justifyContent="center"
              alignItems="center"
              onTap={() => app.onTapNav(idx)}
            >
              <label
                value={item.shortLabel}
                font={idx === s.activeNav ? systemBoldFont(13) : systemFont(13)}
                textAlign="center"
                color={idx === s.activeNav ? primaryText : subText}
                width={segItemW}
                height={18}
              />
      </view>;
          })}
        </view>

}

/**
 * Layer 2 (Overlay): Floating 5-Tab Liquid-Bridged Dock + Expanding Search Pill.
 * Isolated on `CompositorLayer::Overlay` -> dragging/tapping Dock never redraws Layer 1 cards!
 */
export function renderFloatingDock(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const { isLight, primaryText, subText, activeMatFlags } = t;
        {/* 8. Apple iOS 26 Floating Glass TabBar + SearchToolbarBehavior.minimize Expanding Search Pill */}
        <custom-view
          iosClass="ValdiGlassView"
          androidClass="ValdiGlassView"
          macosClass="ValdiGlassView"
          compositorLayer="overlay"
          position="absolute"
          left={16}
          right={16}
          bottom={18}
          height={56}
          flexDirection="row"
          alignItems="center"
          justifyContent="center"
        >
          {s.searchExpanded ? (
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={344}
              height={52}
              borderRadius={26}
              glassBlurRadius={1.35}
              glassTint={isLight ? 'rgba(255,255,255,0.68)' : 'rgba(28,32,48,0.52)'}
              bevelWidth={16}
              refractStrength={16}
              rimIntensity={1.15}
              materialFlags={activeMatFlags}
              springDuration={0.42}
              springBounce={0.22}
              flexDirection="row"
              alignItems="center"
              paddingLeft={14}
              paddingRight={10}
            >
              <label value="⌕" font={systemBoldFont(18)} color={subText} width={22} height={22} marginRight={6} />
              <view flexDirection="row" alignItems="center" flexGrow={1} height={34}>
                {['全部', '液态', '晶体', '玉石'].forEach((tag, ti) => {
                  <view
                    width={54}
                    height={30}
                    borderRadius={15}
                    backgroundColor={s.searchFilter === tag ? '#0A84FF' : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')}
                    justifyContent="center"
                    alignItems="center"
                    marginRight={6}
                    onTap={() => app.animateSpring({ searchFilter: tag, glassMaterial: ti === 0 ? 0 : (ti === 1 ? 0 : ti - 1), actionToast: `搜索筛选：${tag}` })}
                  >
                    <label value={tag} font={systemBoldFont(12)} textAlign="center" color={s.searchFilter === tag ? '#FFFFFF' : primaryText} width={48} height={16} />
      </view>;
                })}
              </view>
              <view
                width={32}
                height={32}
                borderRadius={16}
                backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.20)'}
                justifyContent="center"
                alignItems="center"
                onTap={() => app.animateSpring({ searchExpanded: false }, 380, 28)}
              >
                <label value="×" font={systemBoldFont(16)} textAlign="center" color={primaryText} width={20} height={18} />
              </view>
            </custom-view>
          ) : (
            <view flexDirection="row" alignItems="center" justifyContent="center" height={56}>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                width={s.tabMinimized ? 124 : 254}
                height={48}
                borderRadius={24}
                glassBlurRadius={1.45}
                glassTint={isLight ? 'rgba(255,255,255,0.62)' : 'rgba(20,24,38,0.46)'}
                bevelWidth={10}
                refractStrength={10}
                rimIntensity={0.85}
                mergeGroup={2}
                materialFlags={activeMatFlags}
                springDuration={0.40}
                springBounce={0.18}
                flexDirection="row"
                alignItems="center"
                paddingLeft={4}
                paddingRight={4}
                marginRight={6}
              >
                {s.tabMinimized ? (
                  <custom-view
                    iosClass="LiquidGlassView"
                    androidClass="LiquidGlassView"
                    macosClass="LiquidGlassView"
                    width={116}
                    height={38}
                    borderRadius={19}
                    glassBlurRadius={0.28}
                    glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(255,255,255,0.20)'}
                    bevelWidth={6}
                    refractStrength={8}
                    rimIntensity={0.92}
                    justifyContent="center"
                    alignItems="center"
                    onTap={() => app.animateSpring({ tabMinimized: false }, 380, 28)}
                  >
                    <label value={s.activeTab === 0 ? '✦ 控制' : (s.activeTab === 1 ? '◈ 控件' : (s.activeTab === 2 ? '⚡ 弹窗' : (s.activeTab === 3 ? '◎ 列表' : '◉ 互动')))} font={systemBoldFont(12)} textAlign="center" color={primaryText} width={104} height={18} />
                  </custom-view>
                ) : (
                  <view flexDirection="row" alignItems="center" width={246} height={40}>
                    {/* Sliding Liquid Glass Lens Selection Pill inside Bottom TabBar (C++ VSync AppleSpring!) */}
                    <custom-view
                      iosClass="LiquidGlassView"
                      androidClass="LiquidGlassView"
                      macosClass="LiquidGlassView"
                      position="absolute"
                      left={s.activeTab * 49}
                      top={1}
                      width={48}
                      height={38}
                      borderRadius={19}
                      glassBlurRadius={0.75}
                      glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(255,255,255,0.24)'}
                      bevelWidth={6}
                      refractStrength={9}
                      rimIntensity={0.95}
                      edrSpecularGain={1.55}
                      springDuration={0.36}
                      springBounce={0.16}
                    />
                    {[
                      { label: '控制', idx: 0 },
                      { label: '控件', idx: 1 },
                      { label: '弹窗', idx: 2 },
                      { label: '列表', idx: 3 },
                      { label: '互动', idx: 4 },
                    ].forEach((tb, ti) => {
                      const active = s.activeTab === tb.idx;
                      <view
                        width={48}
                        height={38}
                        borderRadius={19}
                        justifyContent="center"
                        alignItems="center"
                        marginRight={ti < 4 ? 1 : 0}
                        onTap={() => app.animateSpring({ activeTab: tb.idx, menuOpen: false }, 420, 30)}
                      >
                        <label
                          value={tb.label}
                          font={active ? systemBoldFont(12) : systemFont(12)}
                          textAlign="center"
                          color={active ? primaryText : subText}
                          width={44}
                          height={16}
                        />
                        {tb.idx === 3 && s.badgeCount > 0 && !active ? (
                          <view position="absolute" right={5} top={5} width={5} height={5} borderRadius={2.5} backgroundColor="#FF453A" />
                        ) : undefined}
                      </view>;
                    })}
                  </view>
                )}
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                width={44}
                height={44}
                borderRadius={22}
                glassBlurRadius={1.45}
                glassTint={isLight ? 'rgba(255,255,255,0.62)' : 'rgba(20,24,38,0.46)'}
                bevelWidth={9}
                refractStrength={10}
                rimIntensity={0.85}
                mergeGroup={2}
                materialFlags={activeMatFlags}
                springDuration={0.40}
                springBounce={0.18}
                justifyContent="center"
                alignItems="center"
                marginRight={6}
                onTap={() => app.animateSpring({ searchExpanded: true, menuOpen: false }, 380, 28)}
              >
                <label value="⌕" font={systemBoldFont(17)} textAlign="center" color={primaryText} width={24} height={22} />
              </custom-view>
              <custom-view
                iosClass="LiquidGlassView"
                androidClass="LiquidGlassView"
                macosClass="LiquidGlassView"
                width={44}
                height={44}
                borderRadius={22}
                glassBlurRadius={1.45}
                glassTint={isLight ? 'rgba(255,255,255,0.62)' : 'rgba(20,24,38,0.46)'}
                bevelWidth={9}
                refractStrength={10}
                rimIntensity={0.85}
                mergeGroup={2}
                materialFlags={activeMatFlags}
                springDuration={0.40}
                springBounce={0.18}
                justifyContent="center"
                alignItems="center"
                onTap={app.onToggleSheet}
              >
                <label value="▴" font={systemBoldFont(15)} textAlign="center" color={primaryText} width={24} height={20} />
              </custom-view>
            </view>
          )}
        </custom-view>

}

/**
 * Layer 2 (Overlay): All Floating Sheets, Popovers, Modals, Banners, NavStack, and Toasts.
 * Isolated on `CompositorLayer::Overlay` -> animating Sheet/Modals freezes Layer 0 + Layer 1 at 0.0 ms!
 */
export function renderGlassOverlays(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint,
    activeMatFlags, sheetH, sheetBottom, sheetProgress,
  } = t;
  <custom-view
    iosClass="ValdiGlassView"
    androidClass="ValdiGlassView"
    macosClass="ValdiGlassView"
    compositorLayer="overlay"
    position="absolute"
    left={0}
    top={0}
    width="100%"
    height="100%"
  >
        {/* 8b. Floating Liquid Glass Context Menu / Popover (confirmationDialog / materialize) */}
        {s.menuOpen ? (
          <custom-view
            iosClass="LiquidGlassView"
            androidClass="LiquidGlassView"
            macosClass="LiquidGlassView"
            position="absolute"
            right={20}
            top={358}
            width={216}
            height={176}
            borderRadius={24}
            glassBlurRadius={1.85}
            glassTint={isLight ? 'rgba(255,255,255,0.72)' : 'rgba(24,28,44,0.62)'}
            bevelWidth={20}
            refractStrength={20}
            rimIntensity={1.2}
            edrSpecularGain={1.7}
            materialFlags={activeMatFlags}
            springDuration={0.36}
            springBounce={0.22}
            flexDirection="column"
            padding={10}
          >
            {[
              { title: '✦ 切换至极光主题', action: () => app.onTapNav(0) },
              { title: '☾ 切换至暗夜主题', action: () => app.onTapNav(1) },
              { title: '◈ 打开材质实验室', action: () => app.onToggleSheet() },
              { title: '× 关闭浮层菜单',   action: () => {} },
            ].forEach((row, ri) => {
              <view
                width="100%"
                height={36}
                borderRadius={12}
                marginBottom={ri < 3 ? 4 : 0}
                backgroundColor={ri === 3 ? 'rgba(255,59,48,0.22)' : (isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)')}
                justifyContent="center"
                paddingLeft={12}
                onTap={() => { row.action(); app.setState({ menuOpen: false }); }}
              >
                <label value={row.title} font={systemBoldFont(13)} color={ri === 3 ? '#FF6B6B' : primaryText} width={180} height={18} />
      </view>;
            })}
          </custom-view>
        ) : undefined}

        {/* 9. Interactive Liquid Glass Sheet (Apple PresentationDetent + 0.55 Rubber-Band + Grabber Pill) */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          position="absolute"
          left={12}
          right={12}
          bottom={sheetBottom}
          height={sheetH}
          borderRadius={30}
          glassBlurRadius={Math.max(0.15, 1.85 * sheetProgress)}
          glassTint={isLight ? 'rgba(255,255,255,0.58)' : 'rgba(22,26,42,0.44)'}
          bevelWidth={22}
          refractStrength={20 * sheetProgress}
          rimIntensity={1.15}
          edrSpecularGain={1.55}
          materialFlags={activeMatFlags}
          springDuration={s.sheetDragging ? 0.15 : 0.44}
          springBounce={s.sheetDragging ? 0.15 : 0.18}
          flexDirection="column"
          padding={18}
          onTouchStart={app.onSheetTouchStart}
          onDrag={app.onSheetDrag}
          onTouchEnd={app.onSheetTouchEnd}
        >
          {/* Apple home_affordance_base_lph style Grabber Pill */}
          <view
            width={44}
            height={5}
            borderRadius={2.5}
            backgroundColor={isLight ? 'rgba(0,0,0,0.28)' : 'rgba(255,255,255,0.45)'}
            alignSelf="center"
            marginBottom={14}
          />
          <view flexDirection="row" alignItems="center" justifyContent="space-between" height={28} marginBottom={12}>
            <label value="Apple Glass 材质实验室" font={systemBoldFont(17)} color={primaryText} width={220} height={22} />
            <view
              width={56}
              height={28}
              borderRadius={14}
              backgroundColor={isLight ? 'rgba(0,0,0,0.09)' : 'rgba(255,255,255,0.18)'}
              justifyContent="center"
              alignItems="center"
              onTap={app.onToggleSheet}
            >
              <label value="完成" font={systemBoldFont(12)} textAlign="center" color={primaryText} width={44} height={16} />
            </view>
          </view>
          <label
            value="SwiftUI Glass.regular / .clear · QuartzCore 4 介质实时切换"
            font={systemFont(11)}
            color={subText}
            height={16}
            marginBottom={14}
          />
          <view flexDirection="row" height={46} marginBottom={12}>
            {GLASS_MATERIALS.forEach((m, mi) => {
              <view
                flexGrow={1}
                height={46}
                marginRight={mi < 3 ? 8 : 0}
                borderRadius={16}
                backgroundColor={
                  s.glassMaterial === mi
                    ? '#0A84FF'
                    : (isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)')
                }
                justifyContent="center"
                alignItems="center"
                onTap={() => app.animateSpring({ glassMaterial: mi }, 360, 28)}
              >
                <label
                  value={m.label}
                  font={systemBoldFont(13)}
                  textAlign="center"
                  color={s.glassMaterial === mi ? '#FFFFFF' : primaryText}
                  width={72}
                  height={18}
                />
      </view>;
            })}
          </view>
          <label
            value="提示：向下拖拽顶部横条可跟手关闭，向上拉带 0.55 橡皮筋阻尼"
            font={systemFont(11)}
            color={subText}
            textAlign="center"
            height={16}
          />
        </custom-view>
        {/* 10. Top Dynamic Notification Banner (C++ VSync AppleSpring drop-in) */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          position="absolute"
          left="4%"
          top={s.bannerOpen ? 38 : -96}
          width="92%"
          height={64}
          borderRadius={32}
          glassBlurRadius={2.2}
          glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,38,0.80)'}
          bevelWidth={18}
          refractStrength={18}
          rimIntensity={1.25}
          edrSpecularGain={1.75}
          materialFlags={activeMatFlags}
          springDuration={0.46}
          springBounce={0.26}
          flexDirection="row"
          alignItems="center"
          paddingLeft={14}
          paddingRight={16}
          onTap={() => app.animateSpring({ bannerOpen: false }, 360, 26)}
        >
          <view width={36} height={36} borderRadius={18} backgroundColor="#30D158" justifyContent="center" alignItems="center" marginRight={12}>
            <label value="✓" font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={24} height={22} />
          </view>
          <view flexDirection="column" flexGrow={1} height={38} justifyContent="center">
            <label value="AirDrop · Liquid Glass 已就绪" font={systemBoldFont(14)} color={primaryText} height={19} />
            <label value="点击横幅由 C++ AppleSpring 弹性收起" font={systemFont(11)} color={subText} height={16} />
          </view>
        </custom-view>

        {/* 11. Apple SwiftUI .alert Centered Liquid Glass Modal Dialog */}
        {s.alertOpen ? (
          <view
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor="rgba(0,0,0,0.32)"
            justifyContent="center"
            alignItems="center"
          >
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={300}
              height={196}
              borderRadius={30}
              glassBlurRadius={1.9}
              glassTint={isLight ? 'rgba(255,255,255,0.76)' : 'rgba(26,30,48,0.66)'}
              bevelWidth={22}
              refractStrength={20}
              rimIntensity={1.2}
              edrSpecularGain={1.7}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.22}
              flexDirection="column"
              padding={20}
            >
              <label value="应用 Liquid Glass 材质？" font={systemBoldFont(17)} textAlign="center" color={primaryText} width={260} height={24} marginBottom={8} />
              <label
                value="基于 macOS 26 QuartzCore 光学内核"
                font={systemFont(12)}
                textAlign="center"
                color={subText}
                width={260}
                height={18}
              />
              <label
                value="C++ VSync 解析弹簧 · 60/120Hz 零降级"
                font={systemFont(12)}
                textAlign="center"
                color={subText}
                width={260}
                height={18}
                marginBottom={20}
              />
              <view flexDirection="row" height={44}>
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  flexGrow={1}
                  height={44}
                  marginRight={10}
                  borderRadius={22}
                  glassBlurRadius={1.0}
                  glassTint={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.18)'}
                  bevelWidth={14}
                  refractStrength={12}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.setState({ alertOpen: false })}
                >
                  <label value="取消" font={systemBoldFont(14)} textAlign="center" color={primaryText} width={100} height={18} />
                </custom-view>
                <custom-view
                  iosClass="LiquidGlassView"
                  androidClass="LiquidGlassView"
                  macosClass="LiquidGlassView"
                  flexGrow={1}
                  height={44}
                  borderRadius={22}
                  glassBlurRadius={1.0}
                  glassTint="rgba(10,132,255,0.62)"
                  bevelWidth={14}
                  refractStrength={16}
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.animateSpring({ alertOpen: false, bannerOpen: true }, 360, 26)}
                >
                  <label value="确认启用" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={100} height={18} />
                </custom-view>
              </view>
            </custom-view>
          </view>
        ) : undefined}

        {/* 12. Apple SwiftUI.confirmationDialog Bottom Floating Liquid Glass ActionSheet (L18094) */}
        {s.actionSheetOpen ? (
          <view
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor="rgba(0,0,0,0.34)"
            justifyContent="flex-end"
            alignItems="center"
            paddingBottom={24}
          >
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="92%"
              height={208}
              marginBottom={10}
              borderRadius={28}
              glassBlurRadius={2.1}
              glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
              bevelWidth={20}
              refractStrength={18}
              rimIntensity={1.2}
              edrSpecularGain={1.7}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.22}
              flexDirection="column"
              padding={12}
            >
              <label value="Liquid Glass 渲染操作" font={systemFont(12)} textAlign="center" color={subText} width="100%" height={20} marginBottom={8} />
              {[
                { title: '导出 4K 无损光学快照', color: '#0A84FF', fn: () => app.setState({ actionSheetOpen: false, bannerOpen: true }) },
                { title: '切换至 Faceted Crystal 晶体', color: primaryText, fn: () => app.setState({ actionSheetOpen: false, glassMaterial: 1 }) },
                { title: '重置全部光学参数', color: '#FF453A', fn: () => app.setState({ actionSheetOpen: false, stepperVal: 7, loupePos: 0.62, glassMaterial: 0 }) },
              ].forEach((act, ai) => {
                <view
                  width="100%"
                  height={48}
                  borderRadius={16}
                  marginBottom={ai < 2 ? 6 : 0}
                  backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'}
                  justifyContent="center"
                  alignItems="center"
                  onTap={act.fn}
                >
                  <label value={act.title} font={systemBoldFont(15)} textAlign="center" color={act.color} width={260} height={20} />
                </view>;
              })}
            </custom-view>
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width="92%"
              height={54}
              borderRadius={27}
              glassBlurRadius={2.0}
              glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(32,36,56,0.82)'}
              bevelWidth={18}
              refractStrength={16}
              rimIntensity={1.2}
              materialFlags={activeMatFlags}
              justifyContent="center"
              alignItems="center"
              onTap={() => app.setState({ actionSheetOpen: false })}
            >
              <label value="取消" font={systemBoldFont(16)} textAlign="center" color="#0A84FF" width={120} height={22} />
            </custom-view>
          </view>
        ) : undefined}

        {/* 13. Apple SwiftUI.contextMenu(menuItems:preview:) Focused Preview + Attached Glass Menu (L10358) */}
        {s.previewMenuOpen ? (
          <view
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor="rgba(0,0,0,0.42)"
            justifyContent="center"
            alignItems="center"
          >
            {/* Elevated Preview Card */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={296}
              height={160}
              marginBottom={14}
              borderRadius={28}
              glassBlurRadius={1.65}
              glassTint="rgba(175,82,222,0.34)"
              bevelWidth={24}
              refractStrength={24}
              rimIntensity={1.35}
              edrSpecularGain={2.0}
              materialFlags={activeMatFlags}
              springDuration={0.38}
              springBounce={0.28}
              flexDirection="column"
              justifyContent="center"
              padding={20}
            >
              <label value="✦ Tahoe 26 光线追踪预览" font={systemBoldFont(17)} color="#FFFFFF" height={24} marginBottom={8} />
              <label value="SwiftUI.contextMenu(menuItems:preview:)" font={systemFont(12)} color="rgba(255,255,255,0.88)" height={18} marginBottom={6} />
              <label value={`当前模式：${PICKER_MODES[s.pickerIdx]}`} font={systemBoldFont(13)} color="#5AC8FA" height={18} />
            </custom-view>
            {/* Attached Glass Menu */}
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={240}
              height={146}
              borderRadius={24}
              glassBlurRadius={2.0}
              glassTint={isLight ? 'rgba(255,255,255,0.82)' : 'rgba(24,28,46,0.78)'}
              bevelWidth={18}
              refractStrength={18}
              rimIntensity={1.2}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={10}
            >
              {[
                { title: '✦ 应用至全局渲染器', color: primaryText, fn: () => app.setState({ previewMenuOpen: false, bannerOpen: true }) },
                { title: '◈ 切换至晨雾浅色主题', color: primaryText, fn: () => { app.onTapNav(2); app.setState({ previewMenuOpen: false }); } },
                { title: '× 关闭聚焦预览', color: '#FF453A', fn: () => app.setState({ previewMenuOpen: false }) },
              ].forEach((m, mi) => {
                <view
                  width="100%"
                  height={38}
                  borderRadius={12}
                  marginBottom={mi < 2 ? 6 : 0}
                  backgroundColor={isLight ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.12)'}
                  justifyContent="center"
                  paddingLeft={14}
                  onTap={m.fn}
                >
                  <label value={m.title} font={systemBoldFont(13)} color={m.color} width={200} height={18} />
                </view>;
              })}
            </custom-view>
          </view>
        ) : undefined}

        {/* 14. Apple SwiftUI.NavigationStack Liquid Glass Push Transition (L15477) */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          position="absolute"
          left={s.navDetailOpen ? 12 : 440}
          top={56}
          width="94%"
          height={640}
          borderRadius={32}
          glassBlurRadius={2.2}
          glassTint={isLight ? 'rgba(255,255,255,0.84)' : 'rgba(18,22,40,0.82)'}
          bevelWidth={22}
          refractStrength={20}
          rimIntensity={1.2}
          edrSpecularGain={1.7}
          materialFlags={activeMatFlags}
          springDuration={0.44}
          springBounce={0.18}
          flexDirection="column"
          padding={18}
        >
          {/* Floating Liquid Glass Navigation Bar with Circular Back Pill */}
          <view flexDirection="row" alignItems="center" height={44} marginBottom={18}>
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={86}
              height={40}
              borderRadius={20}
              glassBlurRadius={1.2}
              glassTint={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.18)'}
              bevelWidth={12}
              refractStrength={14}
              justifyContent="center"
              alignItems="center"
              marginRight={12}
              onTap={() => app.animateSpring({ navDetailOpen: false }, 360, 28)}
            >
              <label value="‹ 返回" font={systemBoldFont(14)} textAlign="center" color="#0A84FF" width={68} height={20} />
            </custom-view>
            <label value="NavigationStack 详情" font={systemBoldFont(17)} color={primaryText} width={200} height={22} />
          </view>
          <label value="SwiftUI.NavigationStack 液态推入转场" font={systemBoldFont(15)} color={primaryText} height={22} marginBottom={6} />
          <label value="由 C++ VSync AppleSpring 驱动左右无级推入与弹性返回" font={systemFont(12)} color={subText} height={18} marginBottom={18} />
          {[
            { k: '图形后端', v: 'Vulkan 1.1 TBDR · WGSL SSOT' },
            { k: '弹簧引擎', v: 'C++ 解析 3 区间 AppleSpring' },
            { k: '刷新模式', v: PICKER_MODES[s.pickerIdx] },
            { k: '折射等级', v: `${s.stepperVal} / 10` },
            { k: '累计原生控件', v: '39 个 Apple SDK 实证交互组件' },
          ].forEach((item, idx) => {
            <view
              width="100%"
              height={48}
              borderRadius={16}
              marginBottom={idx < 4 ? 10 : 0}
              backgroundColor={isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)'}
              flexDirection="row"
              alignItems="center"
              justifyContent="space-between"
              paddingLeft={14}
              paddingRight={14}
            >
              <label value={item.k} font={systemFont(13)} color={subText} width={110} height={18} />
              <label value={item.v} font={systemBoldFont(13)} textAlign="right" color={primaryText} width={200} height={18} />
            </view>;
          })}
        </custom-view>

        {/* 15. Apple SwiftUI.DatePicker Graphical Liquid Glass Calendar Overlay (L20263) */}
        {s.datePickerOpen ? (
          <view
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor="rgba(0,0,0,0.36)"
            justifyContent="center"
            alignItems="center"
          >
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={316}
              height={324}
              borderRadius={30}
              glassBlurRadius={2.1}
              glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
              bevelWidth={22}
              refractStrength={20}
              rimIntensity={1.2}
              edrSpecularGain={1.7}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={18}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={28} marginBottom={12}>
                <label value={`2026 年 12 月 · ${s.selectedDay} 日`} font={systemBoldFont(16)} color={primaryText} width={200} height={22} />
                <view
                  width={54}
                  height={28}
                  borderRadius={14}
                  backgroundColor="#0A84FF"
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.setState({ datePickerOpen: false })}
                >
                  <label value="完成" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={42} height={16} />
                </view>
              </view>
              <view flexDirection="row" justifyContent="space-between" height={22} marginBottom={8}>
                {['日', '一', '二', '三', '四', '五', '六'].forEach(wd => {
                  <label value={wd} font={systemBoldFont(11)} textAlign="center" color={subText} width={38} height={18} />;
                })}
              </view>
              {CAL_WEEKS.forEach(wk => {
                <view flexDirection="row" justifyContent="space-between" height={40} marginBottom={4}>
                  {wk.forEach(d => {
                    const isSel = d === s.selectedDay;
                    <view
                      width={38}
                      height={38}
                      borderRadius={19}
                      backgroundColor={isSel ? SWATCH_COLORS[s.colorIdx].hex : 'rgba(0,0,0,0)'}
                      justifyContent="center"
                      alignItems="center"
                      onTap={() => { if (d > 0) app.setState({ selectedDay: d }); }}
                    >
                      <label
                        value={d > 0 ? `${d}` : ''}
                        font={isSel ? systemBoldFont(14) : systemFont(13)}
                        textAlign="center"
                        color={isSel ? '#FFFFFF' : primaryText}
                        width={34}
                        height={18}
                      />
                    </view>;
                  })}
                </view>;
              })}
            </custom-view>
          </view>
        ) : undefined}

        {/* 16. Apple SwiftUI.Menu Pull-Down Liquid Glass Menu + LabeledContent / Badge (L7307, L4101, L21390) */}
        {s.pullMenuOpen ? (
          <view
            position="absolute"
            left={0}
            top={0}
            width="100%"
            height="100%"
            backgroundColor="rgba(0,0,0,0.28)"
            justifyContent="center"
            alignItems="center"
          >
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              width={264}
              height={272}
              borderRadius={26}
              glassBlurRadius={2.0}
              glassTint={isLight ? 'rgba(255,255,255,0.86)' : 'rgba(22,26,44,0.82)'}
              bevelWidth={20}
              refractStrength={18}
              rimIntensity={1.2}
              materialFlags={activeMatFlags}
              flexDirection="column"
              padding={14}
            >
              <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24} marginBottom={10}>
                <label value="SwiftUI.Menu 声场选项" font={systemBoldFont(13)} color={subText} width={160} height={18} />
                <label value={`未读 ${s.badgeCount}`} font={systemBoldFont(12)} textAlign="right" color="#FF3B30" width={64} height={18} />
              </view>
              {MENU_CHOICES.forEach((mc, mi) => {
                const chosen = s.menuChoice === mc;
                <view
                  width="100%"
                  height={40}
                  borderRadius={12}
                  marginBottom={6}
                  backgroundColor={chosen ? 'rgba(10,132,255,0.22)' : (isLight ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.10)')}
                  flexDirection="row"
                  alignItems="center"
                  justifyContent="space-between"
                  paddingLeft={12}
                  paddingRight={12}
                  onTap={() => app.setState({ menuChoice: mc, pullMenuOpen: false })}
                >
                  <label value={mc} font={chosen ? systemBoldFont(14) : systemFont(14)} color={primaryText} width={160} height={18} />
                  <label value={chosen ? '✓' : ''} font={systemBoldFont(15)} textAlign="right" color="#0A84FF" width={24} height={18} />
                </view>;
              })}
              <view flexDirection="row" height={36} marginTop={4}>
                <view
                  flexGrow={1}
                  height={36}
                  marginRight={6}
                  borderRadius={14}
                  backgroundColor="rgba(255,59,48,0.22)"
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.setState({ badgeCount: 0, pullMenuOpen: false })}
                >
                  <label value="清零徽标" font={systemBoldFont(12)} textAlign="center" color="#FF453A" width={96} height={16} />
                </view>
                <view
                  flexGrow={1}
                  height={36}
                  borderRadius={14}
                  backgroundColor="rgba(10,132,255,0.24)"
                  justifyContent="center"
                  alignItems="center"
                  onTap={() => app.setState({ badgeCount: s.badgeCount + 1 })}
                >
                  <label value="徽标 +1" font={systemBoldFont(12)} textAlign="center" color="#0A84FF" width={96} height={16} />
                </view>
              </view>
            </custom-view>
          </view>
        ) : undefined}

        {/* 17. Floating Undo Toast / Snackbar Capsule above Floating Dock */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          position="absolute"
          left="8%"
          bottom={s.undoToastOpen ? 82 : -72}
          width="84%"
          height={48}
          borderRadius={24}
          glassBlurRadius={2.0}
          glassTint={isLight ? 'rgba(255,255,255,0.88)' : 'rgba(22,26,42,0.86)'}
          bevelWidth={16}
          refractStrength={16}
          rimIntensity={1.2}
          materialFlags={activeMatFlags}
          springDuration={0.38}
          springBounce={0.24}
          flexDirection="row"
          alignItems="center"
          justifyContent="space-between"
          paddingLeft={16}
          paddingRight={10}
        >
          <label value={s.undoToastMsg || '操作已完成'} font={systemBoldFont(13)} color={primaryText} width={180} height={18} />
          <view
            width={62}
            height={30}
            borderRadius={15}
            backgroundColor="#0A84FF"
            justifyContent="center"
            alignItems="center"
            onTap={() => app.animateSpring({ undoToastOpen: false, inputText: 'Valdi Glass 26' }, 380, 28)}
          >
            <label value="撤销" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={16} />
          </view>
        </custom-view>

  </custom-view>;
}
