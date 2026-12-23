import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { SWATCH_COLORS, SwatchSource } from '../stores/SwatchStore';
import { ExhibitCard } from './ExhibitCard';

const THEME_DOT_NAME = '主题色';

/**
 * Row of accent colours; the selected one sits in a ring. The first dot is the theme's own
 * accent and is selected until a swatch is picked. The selection is the swatch store's, which
 * the gallery root turns into the accent of the theme everything draws with.
 */
export class ColorPickerExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly swatchSource = new SwatchSource(this);

  private readonly themeHandler = (): void => this.swatchSource.store?.set(undefined);
  private readonly swatchHandlers = SWATCH_COLORS.map((_, index) => () => this.swatchSource.store?.set(index));

  private renderDot(name: string, color: string, selected: boolean, ringColor: string, onTap: () => void): void {
    <GlassPressable
      width={40}
      height={40}
      borderRadius={20}
      backgroundColor={selected ? ringColor : 'rgba(0,0,0,0)'}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel={name}
      accessibilityStateSelected={selected}
      onTap={onTap}
    >
      <view width={selected ? 32 : 34} height={selected ? 32 : 34} borderRadius={17} backgroundColor={color} />
    </GlassPressable>;
  }

  onRender(): void {
    const picked = this.swatchSource.resolve();
    const { primaryText, accent, accentText } = this.themeSource.resolve();
    // Outside the gallery root there is no store, and the theme's accent is its own.
    const themeAccent = this.swatchSource.store?.themeAccent ?? accent;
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
        <label value={picked === undefined ? THEME_DOT_NAME : SWATCH_COLORS[picked].name} font={systemBoldFont(13)} textAlign="right" color={accentText} width={80} height={18} />
      </view>
      <view flexDirection="row" alignItems="center" justifyContent="space-between" height={42}>
        {this.renderDot(THEME_DOT_NAME, themeAccent, picked === undefined, primaryText, this.themeHandler)}
        {SWATCH_COLORS.forEach((sw, si) => {
          this.renderDot(sw.name, sw.hex, picked === si, primaryText, this.swatchHandlers[si]);
        })}
      </view>
    </ExhibitCard>;
  }
}
