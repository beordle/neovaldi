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

export function renderControlCenterTab(app: TahoeGlassController, t: ThemeTokens): void {
  const s = app.state;
  const {
    isLight, primaryText, subText, cardTint, mergeLabel,
    segTrackW, segItemW, segIndicatorW, segIndicatorH, segIndicatorX, segIndicatorY,
    sliderTrackW, sliderFillW, liveRefract, activeMatFlags, cardBlur,
    starSize, starPad, activeMergeGap, sheetH, sheetBottom, sheetProgress,
  } = t;
          <view flexDirection="column" width="100%">
        {/* 5. Control Center Glass Card: Wi-Fi, AirDrop + Spring Brightness Slider */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          width="100%"
          height={188}
          marginBottom={10}
          borderRadius={24}
          glassBlurRadius={cardBlur}
          glassTint={cardTint}
          bevelWidth={11}
          refractStrength={liveRefract}
          rimIntensity={0.82}
          materialFlags={activeMatFlags}
          springDuration={0.38}
          springBounce={0.12}
          flexDirection="column"
          padding={12}
        >
          <view flexDirection="row" height={78} marginBottom={8}>
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              flexGrow={1}
              height={78}
              marginRight={10}
              borderRadius={16}
              glassBlurRadius={1.2}
              glassTint="rgba(255,255,255,0.10)"
              bevelWidth={7}
              refractStrength={7 + s.wifiBloom * 10}
              edrSpecularGain={1.45 + s.wifiBloom * 1.2}
              springDuration={0.28}
              springBounce={0.15}
              flexDirection="column"
              padding={10}
              onTouchStart={() => app.animateSpring({ wifiBloom: 1.0 }, 420, 26)}
              onTouchEnd={() => app.animateSpring({ wifiBloom: 0.0 }, 340, 24)}
              onTap={app.onToggleWifi}
            >
              <view
                width={26}
                height={26}
                borderRadius={9}
                backgroundColor={s.wifiOn ? '#0A84FF' : 'rgba(255,255,255,0.28)'}
                justifyContent="center"
                alignItems="center"
                marginBottom={6}
              >
                <label value="✦" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={20} height={18} />
              </view>
              <label value="Wi-Fi" font={systemBoldFont(14)} color={primaryText} height={18} />
              <label value={s.wifiOn ? 'Tahoe-5G' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
            </custom-view>
            <custom-view
              iosClass="LiquidGlassView"
              androidClass="LiquidGlassView"
              macosClass="LiquidGlassView"
              flexGrow={1}
              height={78}
              borderRadius={16}
              glassBlurRadius={1.2}
              glassTint="rgba(255,255,255,0.10)"
              bevelWidth={7}
              refractStrength={7 + s.airdropBloom * 10}
              edrSpecularGain={1.45 + s.airdropBloom * 1.2}
              springDuration={0.28}
              springBounce={0.15}
              flexDirection="column"
              padding={10}
              onTouchStart={() => app.animateSpring({ airdropBloom: 1.0 }, 420, 26)}
              onTouchEnd={() => app.animateSpring({ airdropBloom: 0.0 }, 340, 24)}
              onTap={app.onToggleAirdrop}
            >
              <view
                width={26}
                height={26}
                borderRadius={9}
                backgroundColor={s.airdropOn ? '#30D158' : 'rgba(255,255,255,0.28)'}
                justifyContent="center"
                alignItems="center"
                marginBottom={6}
              >
                <label value="◎" font={systemBoldFont(14)} textAlign="center" color="#FFFFFF" width={20} height={18} />
              </view>
              <label value="AirDrop" font={systemBoldFont(14)} color={primaryText} height={18} />
              <label value={s.airdropOn ? '仅限联系人' : '已关闭'} font={systemFont(11)} color={subText} height={15} />
            </custom-view>
          </view>

          {/* Interactive Spring Slider Bar */}
          <label
            value={`液态折射强度 · ${Math.round(s.sliderPos * 100)}%`}
            font={systemBoldFont(12)}
            color={subText}
            height={18}
            marginBottom={8}
          />
          <view flexDirection="row" alignItems="center" height={36}>
            <view
              width={40}
              height={36}
              borderRadius={18}
              backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.20)'}
              justifyContent="center"
              alignItems="center"
              marginRight={10}
              onTap={() => app.onStepSlider(-1)}
            >
              <label value="−" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
            </view>

            <view
              width={sliderTrackW}
              height={28}
              borderRadius={14}
              backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.18)'}
              marginRight={10}
              touchAreaExtensionTop={10}
              touchAreaExtensionBottom={10}
              touchAreaExtensionLeft={6}
              touchAreaExtensionRight={6}
              onTouchStart={app.onSliderTouchStart}
              onTap={app.onTapSlider}
              onDrag={app.onSliderDrag}
              onTouchEnd={app.onSliderTouchEnd}
            >
            <custom-view
              iosClass="ValdiGlassView"
              androidClass="ValdiGlassView"
              macosClass="ValdiGlassView"
              width={sliderFillW}
              height={28}
              borderRadius={14}
              backgroundColor="#FFFFFF"
            />
            </view>

            <view
              width={40}
              height={36}
              borderRadius={18}
              backgroundColor={isLight ? 'rgba(0,0,0,0.10)' : 'rgba(255,255,255,0.20)'}
              justifyContent="center"
              alignItems="center"
              onTap={() => app.onStepSlider(1)}
            >
              <label value="+" font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
            </view>
          </view>
        </custom-view>

        {/* 6. Compact Interactive Calculator Card */}
        <custom-view
          iosClass="LiquidGlassView"
          androidClass="LiquidGlassView"
          macosClass="LiquidGlassView"
          width="100%"
          height={194}
          marginBottom={10}
          borderRadius={24}
          glassBlurRadius={s.toggleOn ? 1.55 : 0.75}
          glassTint={cardTint}
          bevelWidth={20}
          refractStrength={16}
          rimIntensity={0.95}
          materialFlags={16}
          flexDirection="column"
          padding={12}
        >
          <label value={s.calcDisplay} font={systemFont(30)} textAlign="right" color={primaryText} height={36} marginBottom={6} />
          {CALC_ROWS.forEach(row => {
            <view flexDirection="row" height={36} marginBottom={6}>
              {row.forEach((key, ci) => {
                <view
                  flexGrow={1}
                  height={36}
                  marginRight={ci < 3 ? 8 : 0}
                  borderRadius={18}
                  backgroundColor={
                    s.pressedKey === key
                      ? (ci === 3 ? '#FFD070' : 'rgba(130,136,168,0.88)')
                      : (ci === 3 ? '#FF9F0A' : 'rgba(40,42,56,0.68)')
                  }
                  justifyContent="center"
                  alignItems="center"
                  onTouchStart={() => app.setState({ pressedKey: key })}
                  onTouchEnd={() => app.setState({ pressedKey: '' })}
                  onTap={() => app.onTapCalcKey(key)}
                >
                  <label value={key === 'x' ? '×' : (key === '-' ? '−' : key)} font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={40} height={22} />
      </view>;
              })}
      </view>;
          })}
        </custom-view>

        {/* 7. Apple GlassEffectContainer(spacing: 28) Drag-to-Snap Liquid Bridge + Interactive JFA Star */}
        <view flexDirection="row" alignItems="center" height={86}>
          <custom-view
            iosClass="LiquidGlassView"
            androidClass="LiquidGlassView"
            macosClass="LiquidGlassView"
            width={176}
            height={52}
            borderRadius={26}
            glassBlurRadius={1.2}
            glassTint="rgba(255,255,255,0.18)"
            bevelWidth={18}
            refractStrength={16 + s.mergeBloom * 10}
            edrSpecularGain={1.45 + s.mergeBloom * 1.3}
            mergeGroup={1}
            materialFlags={activeMatFlags}
            springDuration={s.mergeDragging ? 0.15 : 0.44}
            springBounce={s.mergeDragging ? 0.15 : 0.30}
            justifyContent="center"
            alignItems="center"
            marginRight={activeMergeGap}
            touchAreaExtensionTop={8}
            touchAreaExtensionBottom={8}
            onTouchStart={app.onMergeTouchStart}
            onDrag={app.onMergeDrag}
            onTouchEnd={app.onMergeTouchEnd}
            onTap={app.onToggleMerge}
          >
            <label value={mergeLabel} font={systemBoldFont(14)} textAlign="center" color={primaryText} width={160} height={20} />
          </custom-view>
          <custom-view
            iosClass="LiquidGlassView"
            androidClass="LiquidGlassView"
            macosClass="LiquidGlassView"
            width={52}
            height={52}
            borderRadius={26}
            glassBlurRadius={1.2}
            glassTint="rgba(255,255,255,0.18)"
            bevelWidth={18}
            refractStrength={16 + s.mergeBloom * 10}
            edrSpecularGain={1.45 + s.mergeBloom * 1.3}
            mergeGroup={1}
            materialFlags={activeMatFlags}
            justifyContent="center"
            alignItems="center"
            marginRight={14}
            touchAreaExtensionTop={8}
            touchAreaExtensionBottom={8}
            onTouchStart={app.onMergeTouchStart}
            onDrag={app.onMergeDrag}
            onTouchEnd={app.onMergeTouchEnd}
            onTap={app.onToggleMerge}
          >
            <label value={s.merged ? '↔' : '⇄'} font={systemBoldFont(20)} textAlign="center" color={primaryText} width={30} height={24} />
          </custom-view>
          <custom-view
            iosClass="JfaGlassView"
            androidClass="JfaGlassView"
            macosClass="JfaGlassView"
            width={starSize}
            height={starSize}
            marginLeft={starPad}
            jfaShapeKind={1}
            glassBlurRadius={Math.max(0.2, 1.15 - Math.max(0, s.starPulse) * 0.65)}
            bevelWidth={14 + Math.max(0, s.starPulse) * 6}
            refractStrength={14 + Math.max(0, s.starPulse) * 14}
            rimIntensity={1.15 + Math.max(0, s.starPulse) * 0.55}
            edrSpecularGain={1.45 + Math.max(0, s.starPulse) * 1.35}
            springDuration={0.42}
            springBounce={0.32}
            onTap={app.onTapStar}
          />
        </view>

        {/* 8. Interactive Liquid Glass Sheet Trigger Pill (GlassEffectTransition.materialize) */}
          </view>

}
