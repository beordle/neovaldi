import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { JfaGlass, LiquidGlass, MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { CALC_INITIAL_DISPLAY, CALC_ROWS, nextCalcDisplay } from '../exhibits/CalculatorExhibit';
import { MERGED_GAP, mergeLabelFor, SPLIT_GAP } from '../exhibits/MergePillsExhibit';
import { FAINT_GRAIN_MATERIAL_FLAGS, NAV_ITEMS, TahoeGlassState, ThemeTokens } from '../theme/tokens';

export interface DesktopGalleryViewModel {
  t: ThemeTokens;
  title: string;
  meshPreset: TahoeGlassState['meshPreset'];
  activeNav: number;
  onSelectNav: (index: number) => void;
}

interface DesktopGalleryState {
  wifiOn: boolean;
  airdropOn: boolean;
  calcDisplay: string;
  merged: boolean;
  mergeClicks: number;
}

/** The wide layout: a sidebar of wallpaper themes beside a control card, a calculator and the merge pills. */
export class DesktopGallery extends StatefulComponent<DesktopGalleryViewModel, DesktopGalleryState> {
  state: DesktopGalleryState = {
    wifiOn: true,
    airdropOn: true,
    calcDisplay: CALC_INITIAL_DISPLAY,
    merged: true,
    mergeClicks: 0,
  };

  private readonly navHandlers = NAV_ITEMS.map((_, index) => () => this.viewModel.onSelectNav(index));
  private readonly calcKeyHandlers: { [key: string]: () => void } = {};

  onCreate(): void {
    CALC_ROWS.forEach(row => {
      row.forEach(key => {
        this.calcKeyHandlers[key] = () => this.setState({ calcDisplay: nextCalcDisplay(this.state.calcDisplay, key) });
      });
    });
  }

  private animateSpring(partial: Partial<DesktopGalleryState>, motion: SpringAnimationOptions = GlassMotion.settle): void {
    this.animate(motion, () => {
      this.setState(partial);
    });
  }

  private onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn });
  };

  private onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn });
  };

  private onToggleMerge = (): void => {
    this.animateSpring({ merged: !this.state.merged, mergeClicks: this.state.mergeClicks + 1 }, GlassMotion.bouncy);
  };

  onRender(): void {
    const s = this.state;
    const { t, title, meshPreset, activeNav } = this.viewModel;
    const { primaryText, subText, cardTint } = t;
    const mergeLabel = mergeLabelFor(s.merged, s.mergeClicks);
    <view width="100%" height="100%" flexDirection="row" padding={16}>
      <MeshGradient
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        meshPreset={meshPreset}
      />

      <OpticalView
        position="absolute"
        left={180}
        top={210}
        right={40}
        height={56}
        borderRadius={28}
        backgroundColor="#FFCC33"
        backgroundColorEnd="#FF5E62"
        gradAngle={0}
      />

      <LiquidGlass
        width={232}
        height="100%"
        borderRadius={24}
        glassBlurRadius={1.55}
        glassTint={cardTint}
        bevelWidth={20}
        refractStrength={16}
        rimIntensity={0.92}
        materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
        flexDirection="column"
        padding={18}
        marginRight={18}
        clipToBounds={true}
      >
        <label value="Valdi TSX" font={systemBoldFont(20)} color={primaryText} height={28} marginBottom={4} />
        <label value="Hermes · C++ Yoga · Metal" font={systemFont(12)} color={subText} height={20} marginBottom={18} />

        {NAV_ITEMS.forEach((item, idx) => {
          const active = idx === activeNav;
          <GlassPressable
            height={40}
            borderRadius={14}
            backgroundColor={active ? 'rgba(255,255,255,0.24)' : 'rgba(255,255,255,0.06)'}
            justifyContent="center"
            paddingLeft={14}
            marginBottom={8}
            onTap={this.navHandlers[idx]}
          >
            <label
              value={item.label}
              font={active ? systemBoldFont(14) : systemFont(14)}
              color={primaryText}
              height={20}
            />
          </GlassPressable>;
        })}
      </LiquidGlass>

      <view flexGrow={1} flexDirection="column" padding={8}>
        <label value={title} font={systemBoldFont(26)} color={primaryText} height={34} marginBottom={4} />
        <label
          value="TahoeGlassApp.tsx -> .valdimodule -> Hermes -> C++ Yoga -> ValdiGlassViewManager -> Apple Metal"
          font={systemFont(12)}
          color={subText}
          height={20}
          marginBottom={18}
        />

        <view flexDirection="row" height={310} marginBottom={22}>
          <LiquidGlass
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={300}
            marginRight={18}
            borderRadius={28}
            glassBlurRadius={1.5}
            glassTint={cardTint}
            bevelWidth={22}
            refractStrength={18}
            rimIntensity={0.95}
            materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
            flexDirection="column"
            padding={20}
          >
            <label value="Control Center" font={systemBoldFont(19)} color={primaryText} height={26} marginBottom={14} />

            <view flexDirection="row" height={96} marginBottom={14}>
              <GlassPlatter
                flexGrow={1}
                flexShrink={1}
                flexBasis={0}
                height={96}
                marginRight={12}
                borderRadius={20}
                flexDirection="column"
                padding={12}
                onTap={this.onToggleWifi}
              >
                <view
                  width={28}
                  height={28}
                  borderRadius={10}
                  backgroundColor={s.wifiOn ? '#0A84FF' : 'rgba(255,255,255,0.28)'}
                  marginBottom={8}
                />
                <label value="Wi-Fi" font={systemBoldFont(14)} color={primaryText} height={18} />
                <label value={s.wifiOn ? 'Tahoe-5G' : 'Off'} font={systemFont(11)} color={subText} height={15} />
              </GlassPlatter>

              <GlassPlatter
                flexGrow={1}
                flexShrink={1}
                flexBasis={0}
                height={96}
                borderRadius={20}
                flexDirection="column"
                padding={12}
                onTap={this.onToggleAirdrop}
              >
                <view
                  width={28}
                  height={28}
                  borderRadius={10}
                  backgroundColor={s.airdropOn ? '#30D158' : 'rgba(255,255,255,0.28)'}
                  marginBottom={8}
                />
                <label value="AirDrop" font={systemBoldFont(14)} color={primaryText} height={18} />
                <label value={s.airdropOn ? 'Contacts Only' : 'Off'} font={systemFont(11)} color={subText} height={15} />
              </GlassPlatter>
            </view>

            <view
              height={36}
              borderRadius={18}
              backgroundColor="rgba(255,255,255,0.88)"
              justifyContent="center"
              paddingLeft={16}
            >
              <label value="Real .valdimodule · 120 FPS Metal" font={systemBoldFont(13)} color="#141418" height={18} />
            </view>
          </LiquidGlass>

          <LiquidGlass
            width={280}
            height={300}
            borderRadius={28}
            glassBlurRadius={1.55}
            glassTint={cardTint}
            bevelWidth={22}
            refractStrength={18}
            rimIntensity={0.95}
            materialFlags={FAINT_GRAIN_MATERIAL_FLAGS}
            flexDirection="column"
            padding={18}
          >
            <view flexDirection="row" height={14} marginBottom={8}>
              <view width={12} height={12} borderRadius={6} backgroundColor="#FF5F56" marginRight={7} />
              <view width={12} height={12} borderRadius={6} backgroundColor="#FFBD2E" marginRight={7} />
              <view width={12} height={12} borderRadius={6} backgroundColor="#27C93F" />
            </view>

            <label
              value={s.calcDisplay}
              font={systemFont(42)}
              textAlign="right"
              color={primaryText}
              height={52}
              marginBottom={10}
            />

            {CALC_ROWS.forEach(row => {
              <view flexDirection="row" height={48} marginBottom={8}>
                {row.forEach((key, ci) => {
                  <GlassPressable
                    flexGrow={1}
                    flexShrink={1}
                    flexBasis={0}
                    height={48}
                    marginRight={ci < 3 ? 8 : 0}
                    borderRadius={24}
                    backgroundColor={ci === 3 ? '#FF9F0A' : 'rgba(40,42,56,0.68)'}
                    justifyContent="center"
                    alignItems="center"
                    onTap={this.calcKeyHandlers[key]}
                  >
                    <label
                      value={key}
                      font={systemBoldFont(18)}
                      textAlign="center"
                      color="#FFFFFF"
                      width={40}
                      height={24}
                    />
                  </GlassPressable>;
                })}
              </view>;
            })}
          </LiquidGlass>
        </view>

        <view flexDirection="row" alignItems="center" height={96}>
          <LiquidGlass
            width={230}
            height={58}
            borderRadius={29}
            glassBlurRadius={1.25}
            glassTint="rgba(255,255,255,0.16)"
            bevelWidth={18}
            refractStrength={16}
            mergeGroup={1}
            justifyContent="center"
            alignItems="center"
            marginRight={s.merged ? MERGED_GAP : SPLIT_GAP}
            onTap={this.onToggleMerge}
          >
            <label value={mergeLabel} font={systemBoldFont(15)} textAlign="center" color={primaryText} width={200} height={22} />
          </LiquidGlass>

          <LiquidGlass
            width={58}
            height={58}
            borderRadius={29}
            glassBlurRadius={1.25}
            glassTint="rgba(255,255,255,0.16)"
            bevelWidth={18}
            refractStrength={16}
            mergeGroup={1}
            justifyContent="center"
            alignItems="center"
            marginRight={28}
            onTap={this.onToggleMerge}
          >
            <label value="+" font={systemBoldFont(24)} textAlign="center" color={primaryText} width={30} height={28} />
          </LiquidGlass>

          <JfaGlass
            width={84}
            height={84}
            jfaShapeKind={1}
            glassBlurRadius={1.15}
            bevelWidth={14}
            refractStrength={14}
            rimIntensity={1.15}
          />
        </view>
      </view>
    </view>;
  }
}
