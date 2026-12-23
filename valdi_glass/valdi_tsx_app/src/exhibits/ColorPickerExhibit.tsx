import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS, ThemeTokens } from '../theme/tokens';

export interface ColorPickerViewModel {
  t: ThemeTokens;
  /** Selected swatch. Owned by the gallery because other exhibits and the date picker take their accent from it. */
  colorIdx: number;
  onSelectColor: (index: number) => void;
}

/** Row of colour swatches; the selected one sits in a white ring. */
export class ColorPickerExhibit extends Component<ColorPickerViewModel> {
  private readonly swatchHandlers = SWATCH_COLORS.map((_, index) => () => this.viewModel.onSelectColor(index));

  onRender(): void {
    const { t, colorIdx } = this.viewModel;
    const { primaryText, cardTint, liveRefract, activeMaterial, cardBlur } = t;
    <LiquidGlass
      {...GlassMaterials.row}
      width="100%"
      height={92}
      marginBottom={8}
      borderRadius={22}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={22} marginBottom={10}>
        <label value="ColorPicker · 液态调色盘" font={systemBoldFont(14)} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} height={19} />
        <label value={SWATCH_COLORS[colorIdx].name} font={systemBoldFont(13)} textAlign="right" color={SWATCH_COLORS[colorIdx].hex} width={80} height={18} />
      </view>
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={42}>
        {SWATCH_COLORS.forEach((sw, si) => {
          <GlassPressable
            width={40}
            height={40}
            borderRadius={20}
            backgroundColor={colorIdx === si ? 'rgba(255,255,255,0.92)' : 'rgba(0,0,0,0)'}
            justifyContent="center"
            alignItems="center"
            accessibilityLabel={sw.name}
            accessibilityStateSelected={colorIdx === si}
            onTap={this.swatchHandlers[si]}
          >
            <view
              width={colorIdx === si ? 32 : 34}
              height={colorIdx === si ? 32 : 34}
              borderRadius={17}
              backgroundColor={sw.hex}
            />
          </GlassPressable>;
        })}
      </view>
    </LiquidGlass>;
  }
}
