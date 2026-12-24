import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { GlassWheelPicker } from 'glass_kit/src/GlassWheelPicker';
import { Component } from 'valdi_core/src/Component';
import { DisplaySettingsSource, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

/** The kit's wheel. What it picks is the display settings' mode, which two overlays show too. */
export class WheelPickerExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly settingsSource = new DisplaySettingsSource(this);

  private onChange = (index: number): void => {
    this.settingsSource.store?.selectMode(index);
  };

  onRender(): void {
    const { primaryText, secondaryText, accentText } = this.themeSource.resolve();
    <ExhibitCard
      material="stage"
      width="100%"
      height={122}
      marginBottom={spacing.cardGap}
      flexDirection="row"
      alignItems="center"
    >
      <view flexDirection="column" width={128} height={90} justifyContent="center" marginRight={10}>
        <label {...type.title} value="Wheel Picker" color={primaryText} marginBottom={4} />
        <label {...type.caption} value="SwiftUI.Picker 滚轮" color={secondaryText} marginBottom={6} />
        <label {...type.caption} value="上下拖拽或点击切换" color={accentText} />
      </view>
      <layout flexGrow={1} flexShrink={1} flexBasis={0}>
        <GlassWheelPicker
          options={PICKER_MODES}
          selectedIndex={this.settingsSource.resolve().modeIndex}
          onChange={this.onChange}
          accessibilityLabel="刷新模式"
        />
      </layout>
    </ExhibitCard>;
  }
}
