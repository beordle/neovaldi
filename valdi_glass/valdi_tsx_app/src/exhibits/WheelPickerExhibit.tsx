import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DisplaySettingsSource, PICKER_MODES } from '../stores/DisplaySettingsStore';
import { TouchPointEvent } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

/** Finger travel that moves the wheel by one row, in points. */
const ROW_TRAVEL = 22;

/**
 * Wheel picker: drag up or down, or tap the row above or below the selection. The selected row
 * is the display settings' mode, which two overlays show too.
 */
export class WheelPickerExhibit extends Component {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly settingsSource = new DisplaySettingsSource(this);

  private dragBaseIndex = 0;

  private get index(): number {
    return this.settingsSource.resolve().modeIndex;
  }

  private select(index: number): void {
    this.settingsSource.store?.selectMode(index);
  }

  private onTouchStart = (): void => {
    this.dragBaseIndex = this.index;
  };

  private onDrag = (e: TouchPointEvent): void => {
    const dy = e.deltaY ?? 0;
    const step = Math.round(-dy / ROW_TRAVEL);
    const nextIdx = Math.max(0, Math.min(PICKER_MODES.length - 1, this.dragBaseIndex + step));
    if (nextIdx !== this.index) {
      this.animate(GlassMotion.select, () => {
        this.select(nextIdx);
      });
    }
  };

  private onTapPrevious = (): void => {
    if (this.index > 0) {
      this.select(this.index - 1);
    }
  };

  private onTapNext = (): void => {
    if (this.index < PICKER_MODES.length - 1) {
      this.select(this.index + 1);
    }
  };

  onRender(): void {
    const { index } = this;
    const theme = this.themeSource.resolve();
    const { isLight, primaryText, secondaryText } = theme;
    const neighbourColor = isLight ? 'rgba(0,0,0,0.34)' : 'rgba(255,255,255,0.42)';
    <ExhibitCard
      material="stage"
      width="100%"
      height={122}
      marginBottom={12}
      borderRadius={24}
      flexDirection="row"
      alignItems="center"
      padding={14}
    >
      <view flexDirection="column" width={128} height={90} justifyContent="center" marginRight={10}>
        <label value="Wheel Picker" font={systemBoldFont(15)} color={primaryText} height={20} marginBottom={4} />
        <label value="SwiftUI.Picker 滚轮" font={systemFont(11)} color={secondaryText} height={16} marginBottom={6} />
        <label value="上下拖拽或点击切换" font={systemFont(10)} color={theme.accent} height={14} />
      </view>
      <view
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={96}
        justifyContent="center"
        alignItems="center"
        onTouchStart={this.onTouchStart}
        onDrag={this.onDrag}
      >
        {/* Selection band behind the centre row */}
        <GlassPlatter
          position="absolute"
          left={0}
          top={31}
          width="100%"
          height={34}
          borderRadius={17}
        />
        <GlassPressable
          width="100%"
          height={28}
          justifyContent="center"
          alignItems="center"
          onTap={this.onTapPrevious}
        >
          <label
            value={index > 0 ? PICKER_MODES[index - 1] : ''}
            font={systemFont(11)}
            textAlign="center"
            color={neighbourColor}
            width="100%"
            height={16}
          />
        </GlassPressable>
        <view width="100%" height={34} justifyContent="center" alignItems="center">
          <label
            value={PICKER_MODES[index]}
            font={systemBoldFont(13)}
            textAlign="center"
            color={primaryText}
            width="100%"
            height={18}
          />
        </view>
        <GlassPressable
          width="100%"
          height={28}
          justifyContent="center"
          alignItems="center"
          onTap={this.onTapNext}
        >
          <label
            value={index < PICKER_MODES.length - 1 ? PICKER_MODES[index + 1] : ''}
            font={systemFont(11)}
            textAlign="center"
            color={neighbourColor}
            width="100%"
            height={16}
          />
        </GlassPressable>
      </view>
    </ExhibitCard>;
  }
}
