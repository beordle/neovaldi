import { GlassButton } from 'glass_kit/src/GlassButton';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

interface ButtonStylesState {
  /** Status line under the title: which button was tapped last. */
  status: string;
}

/** The optics of the two styles at rest and under the finger: sharper and shallower than the kit's own button. */
const GLASS_STYLE = { glassBlurRadius: 1.1, bevelWidth: 8, refractStrength: 8, rimIntensity: 0.82, edrSpecularGain: 1.35 };
const GLASS_STYLE_PRESSED = { refractStrength: 18, edrSpecularGain: 2.6 };
const PROMINENT_STYLE = { glassBlurRadius: 1.0, bevelWidth: 8, refractStrength: 9, rimIntensity: 0.85, edrSpecularGain: 1.45 };
const PROMINENT_STYLE_PRESSED = { refractStrength: 20, edrSpecularGain: 2.7 };
const BUTTON_HEIGHT = GLASS_METRICS.height.bar;

/** The `.glass` and `.glassProminent` button styles: the kit's button, squashing and brightening under the finger. */
export class ButtonStylesExhibit extends Exhibit<ExhibitViewModel, ButtonStylesState> {
  state: ButtonStylesState = { status: '点击或拖拽体验 iOS 26 原生控件' };

  protected memoryKey(): string {
    return 'buttonStyles';
  }

  private onGlassTap = (): void => this.setState({ status: '已触发 .glass 轻盈液态按钮！' });

  private onProminentTap = (): void => this.setState({ status: '已触发 .glassProminent 高亮主按钮！' });

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <ExhibitCard
      material="panel"
      width="100%"
      height={138}
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <label {...type.title} value="GlassButtonStyle · .glass / .glassProminent" color={primaryText} marginBottom={4} />
      <label {...type.caption} value={this.state.status} color={secondaryText} marginBottom={14} />
      <view flexDirection="row" alignItems="center" height={BUTTON_HEIGHT}>
        <GlassButton
          label=".glass 按钮"
          height={BUTTON_HEIGHT}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          marginRight={spacing.gap}
          optics={GLASS_STYLE}
          pressedOptics={GLASS_STYLE_PRESSED}
          glassMaterial={activeMaterial}
          onTap={this.onGlassTap}
        />
        <GlassButton
          label=".glassProminent"
          role="accent"
          height={BUTTON_HEIGHT}
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          optics={PROMINENT_STYLE}
          pressedOptics={PROMINENT_STYLE_PRESSED}
          glassMaterial={activeMaterial}
          onTap={this.onProminentTap}
        />
      </view>
    </ExhibitCard>;
  }
}
