import { StatefulComponent } from 'valdi_core/src/Component';
import { GlassMaterial, GlassMode } from './GlassAttributes';
import { DragGesture, DragHandlers, DragSample } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { rubberBand, uprightOverdrag, uprightValueAt } from './GlassGeometry';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassKeyPress } from './GlassKeys';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { sliderValueAfter } from './GlassValueKeys';

const DEFAULT_WIDTH = GLASS_METRICS.space(16);
const DEFAULT_HEIGHT = GLASS_METRICS.space(40);
/** How much a full overstretch narrows and lengthens the capsule, in points. */
const STRETCH_NARROWING = 6;
const STRETCH_LENGTHENING = 10;
/** How much the capsule swells while a finger is on it. */
const HELD_SCALE = 1.04;
/** The fill never gets shorter than a cap, so it stays visible at 0. */
const MIN_FILL_HEIGHT = 14;
const ICON_SIZE = 24;
/** Between the icon and the bottom of the capsule. */
const ICON_INSET = GLASS_METRICS.space(3);
/** The value from which the fill has risen behind the icon. */
const ICON_ON_FILL_VALUE = 0.25;
/** The touch area reaches this far past either side. */
const SIDE_REACH = GLASS_METRICS.space(1);

/** The drag handlers of a capsule that is out of use: each one named, and none there. */
const NO_HANDLERS: DragHandlers = { onTouch: undefined, onTouchStart: undefined, onTouchEnd: undefined };

export interface GlassCapsuleSliderViewModel {
  /** Current value, from 0 at the bottom to 1 at the top. */
  value: number;
  /** Called continuously while the value changes. */
  onChange: (value: number) => void;
  /** Called once with the final value when the finger lifts. */
  onCommit?: (value: number) => void;
  /** Drawn at the foot of the capsule; it takes the colour that reads on the fill once the fill is behind it. */
  icon?: GlassIconName;
  /** Size of the capsule at rest. Default to 64 by 160. */
  width?: number;
  height?: number;
  /** What a screen reader says: the control has no text of its own. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Material tier, mode and blur of the capsule's glass. Default to those of a card. */
  glassMaterial?: GlassMaterial;
  glassMode?: GlassMode;
  glassBlurRadius?: number;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassCapsuleSliderState {
  /** Rubber-band overstretch past either end, from -1 to 1; a full one is never quite reached. */
  over: number;
  /** Whether a finger is on the capsule, which swells under it. */
  held: boolean;
}

/**
 * An upright glass capsule whose fill follows the finger, as the brightness and volume capsules
 * of a control centre do. It stands on the wallpaper. Dragged past either end, the capsule
 * stretches a little and springs back.
 *
 * It is not `GlassSlider` turned on its side: that one is a flat bar on a card with a fill that
 * overshoots, this one is glass of its own that deforms and carries an icon. It lies along the
 * direction a page scrolls in, so its drag keeps the page still: a touch that keeps the page
 * still is never taken by it, and this drag has no cancel.
 */
export class GlassCapsuleSlider extends StatefulComponent<GlassCapsuleSliderViewModel, GlassCapsuleSliderState> {
  state: GlassCapsuleSliderState = { over: 0, held: false };

  private readonly themeSource = new GlassThemeSource(this);

  private get restingHeight(): number {
    return this.viewModel.height ?? DEFAULT_HEIGHT;
  }

  private readonly drag = new DragGesture(this, {
    claimsScroll: true,
    onBegin: sample => {
      this.setState({ held: true });
      this.follow(sample);
    },
    onMove: sample => this.follow(sample),
    onEnd: () => {
      this.setState({ over: 0, held: false });
      this.viewModel.onCommit?.(this.viewModel.value);
    },
  });

  private follow(sample: DragSample): void {
    if (this.viewModel.enabled === false) {
      return;
    }
    const length = this.restingHeight;
    const value = uprightValueAt(sample.y, length);
    if (value !== this.viewModel.value) {
      this.viewModel.onChange(value);
    }
    this.setState({ over: rubberBand(uprightOverdrag(sample.y, length), STRETCH_LENGTHENING) / STRETCH_LENGTHENING });
  }

  private readonly keys = new GlassFocusKeys(press => this.onKey(press));

  /** A key pressed while the capsule has keyboard focus: the fill moves a twentieth of its height, or to an end. */
  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false || this.drag.dragging) {
      return false;
    }
    const value = sliderValueAfter(press, this.viewModel.value);
    if (value === undefined) {
      return false;
    }
    if (value !== this.viewModel.value) {
      this.animate(GlassMotion.select, () => {
        this.viewModel.onChange(value);
      });
      this.viewModel.onCommit?.(value);
    }
    return true;
  }

  onRender(): void {
    const { value, icon, accessibilityLabel, glassMaterial, glassMode, glassBlurRadius } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const width = this.viewModel.width ?? DEFAULT_WIDTH;
    const height = this.restingHeight;
    const stretch = Math.abs(this.state.over);
    const fillHeight = Math.max(MIN_FILL_HEIGHT, height * value);
    const contentOpacity = disabled ? theme.disabledOpacity : undefined;
    <LiquidGlass
      {...GlassMaterials.card}
      width={width - stretch * STRETCH_NARROWING}
      height={height + stretch * STRETCH_LENGTHENING}
      borderRadius={GLASS_METRICS.radius.card}
      glassMode={glassMode}
      glassBlurRadius={glassBlurRadius ?? GlassMaterials.card.glassBlurRadius}
      glassTint={theme.trackTint}
      glassMaterial={glassMaterial}
      clipToBounds={true}
      scaleX={this.state.held ? HELD_SCALE : 1}
      scaleY={this.state.held ? HELD_SCALE : 1}
      justifyContent="flex-end"
      alignItems="center"
      touchAreaExtensionLeft={SIDE_REACH}
      touchAreaExtensionRight={SIDE_REACH}
      elementRef={this.keys}
      accessibilityCategory="input"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={`${Math.round(value * 100)}%`}
      accessibilityStateDisabled={disabled ? true : undefined}
      {...(disabled ? NO_HANDLERS : this.drag.handlers)}
    >
      <view width="100%" height={fillHeight} backgroundColor={theme.accent} opacity={contentOpacity} />
      {icon !== undefined ? (
        <layout position="absolute" bottom={ICON_INSET}>
          <GlassIcon
            name={icon}
            size={ICON_SIZE}
            color={!disabled && value > ICON_ON_FILL_VALUE ? theme.onAccent : theme.primaryText}
            opacity={contentOpacity}
          />
        </layout>
      ) : undefined}
    </LiquidGlass>;
  }
}
