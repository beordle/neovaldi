import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { ExhibitCard } from './ExhibitCard';

/**
 * Row of colour swatches; the selected one sits in a white ring. The selection is the swatch
 * store's, which the other list exhibits and the date picker take their accent from.
 */
export class ColorPickerExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly swatchSource = new SwatchSource(this);

  private readonly swatchHandlers = SWATCH_COLORS.map((_, index) => () => this.swatchSource.store?.set(index));

  onRender(): void {
    const colorIdx = this.swatchSource.resolve();
    const { primaryText } = this.themeSource.resolve();
    <ExhibitCard
      material="row"
      width="100%"
      height={92}
      marginBottom={8}
      borderRadius={22}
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
    </ExhibitCard>;
  }
}
