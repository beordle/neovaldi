import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { refractStrengthFor } from '../theme/GalleryOptics';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Height of a tile: its padding, the icon well, the gap under it and the two lines of text. */
const TILE_HEIGHT = spacing.tilePadding * 2 + height.well + spacing.rowGap + type.title.height + type.caption.height;

/** The refraction values the − and + buttons move between. */
const STEP_RATIOS = [0.06, 0.28, 0.52, 0.76, 1.0];
/** Two values closer than this count as the same step. */
const STEP_TOLERANCE = 0.005;

/** The nearest step below (`direction` -1) or above (1) `current`, if there is one. */
function stepFrom(current: number, direction: -1 | 1): number | undefined {
  return direction > 0
    ? STEP_RATIOS.find(step => step > current + STEP_TOLERANCE)
    : [...STEP_RATIOS].reverse().find(step => step < current - STEP_TOLERANCE);
}

interface ControlCardState {
  wifiOn: boolean;
  airdropOn: boolean;
  /** The value under the finger while the slider is dragged; the page's refraction follows on release. */
  heldRefraction?: number;
}

/**
 * Control Center card: Wi-Fi and AirDrop tiles over the slider that shows and sets the page's
 * refraction. The card bends by the slider's live position while it is dragged; the rest of the
 * page follows once it settles.
 */
export class ControlCardExhibit extends Exhibit<ExhibitViewModel, ControlCardState> {
  state: ControlCardState = {
    wifiOn: true,
    airdropOn: true,
  };

  protected memoryKey(): string {
    return 'controlCard';
  }

  protected restingState(): Partial<ControlCardState> {
    return { heldRefraction: undefined };
  }

  /** The refraction on display: the finger's during a drag, the page's otherwise. */
  private liveRefraction(): number {
    return this.state.heldRefraction ?? this.opticsSource.resolve().refraction;
  }

  private onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn });
  };

  private onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn });
  };

  private onSliderChange = (value: number): void => {
    this.setState({ heldRefraction: value });
  };

  // The page took the touch: what the slider shows is the page's own value again.
  private onSliderCancel = (): void => {
    this.setState({ heldRefraction: undefined });
  };

  private onSliderCommit = (value: number): void => {
    this.opticsSource.store?.setRefraction(value);
    this.setState({ heldRefraction: undefined });
  };

  /** Moves to the nearest step below (`direction` -1) or above (1) the current value, if there is one. */
  private stepSlider(direction: -1 | 1): void {
    const next = stepFrom(this.opticsSource.resolve().refraction, direction);
    if (next !== undefined) {
      this.animate(GlassMotion.select, () => this.opticsSource.store?.setRefraction(next));
    }
  }

  private onStepDown = (): void => this.stepSlider(-1);
  private onStepUp = (): void => this.stepSlider(1);

  onRender(): void {
    const s = this.state;
    const refraction = this.liveRefraction();
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText, controlFill } = theme;
    <ExhibitCard
      material="panel"
      width="100%"
      height={188}
      marginBottom={spacing.cardGap}
      refractStrength={refractStrengthFor(refraction)}
      flexDirection="column"
    >
      <view flexDirection="row" height={TILE_HEIGHT} marginBottom={spacing.gap}>
        <GlassPlatter
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={TILE_HEIGHT}
          marginRight={spacing.gap}
          borderRadius={radius.inset}
          flexDirection="column"
          padding={spacing.tilePadding}
          accessibilityStateSelected={s.wifiOn}
          onTap={this.onToggleWifi}
        >
          <view
            width={height.well}
            height={height.well}
            borderRadius={radius.well}
            backgroundColor={s.wifiOn ? theme.accent : controlFill}
            justifyContent="center"
            alignItems="center"
            marginBottom={spacing.rowGap}
          >
            <GlassIcon name="wifi" size={18} color={s.wifiOn ? theme.onAccent : primaryText} />
          </view>
          <label {...type.title} value="Wi-Fi" color={primaryText} />
          <label {...type.caption} value={s.wifiOn ? 'Tahoe-5G' : '已关闭'} color={secondaryText} />
        </GlassPlatter>
        <GlassPlatter
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          height={TILE_HEIGHT}
          borderRadius={radius.inset}
          flexDirection="column"
          padding={spacing.tilePadding}
          accessibilityStateSelected={s.airdropOn}
          onTap={this.onToggleAirdrop}
        >
          <view
            width={height.well}
            height={height.well}
            borderRadius={radius.well}
            backgroundColor={s.airdropOn ? theme.accent : controlFill}
            justifyContent="center"
            alignItems="center"
            marginBottom={spacing.rowGap}
          >
            <GlassIcon name="target" size={18} color={s.airdropOn ? theme.onAccent : primaryText} />
          </view>
          <label {...type.title} value="AirDrop" color={primaryText} />
          <label {...type.caption} value={s.airdropOn ? '仅限联系人' : '已关闭'} color={secondaryText} />
        </GlassPlatter>
      </view>

      <label
        {...type.labelStrong}
        value={`液态折射强度 · ${Math.round(refraction * 100)}%`}
        color={secondaryText}
        marginBottom={spacing.gap}
      />
      <view flexDirection="row" alignItems="center" height={height.compact}>
        <GlassPressable
          width={height.control}
          height={height.compact}
          borderRadius={pillRadius(height.compact)}
          backgroundColor={controlFill}
          justifyContent="center"
          alignItems="center"
          marginRight={spacing.gap}
          accessibilityLabel="减弱折射"
          enabled={stepFrom(refraction, -1) !== undefined}
          {...touchArea(height.control, height.compact)}
          onTap={this.onStepDown}
        >
          <GlassIcon name="minus" size={20} color={primaryText} />
        </GlassPressable>

        <layout flexGrow={1} flexShrink={1} flexBasis={0} marginRight={spacing.gap}>
          <GlassSlider
            value={refraction}
            onChange={this.onSliderChange}
            onCommit={this.onSliderCommit}
            onCancel={this.onSliderCancel}
            accessibilityLabel="液态折射强度"
          />
        </layout>

        <GlassPressable
          width={height.control}
          height={height.compact}
          borderRadius={pillRadius(height.compact)}
          backgroundColor={controlFill}
          justifyContent="center"
          alignItems="center"
          accessibilityLabel="增强折射"
          enabled={stepFrom(refraction, 1) !== undefined}
          {...touchArea(height.control, height.compact)}
          onTap={this.onStepUp}
        >
          <GlassIcon name="plus" size={20} color={primaryText} />
        </GlassPressable>
      </view>
    </ExhibitCard>;
  }
}
