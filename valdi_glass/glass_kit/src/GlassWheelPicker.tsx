import { StatefulComponent } from 'valdi_core/src/Component';
import { DragGesture, DragRelease, DragSample } from './GlassDrag';
import { GlassFocusKeys } from './GlassFocusKeys';
import { rubberBandClamp } from './GlassGeometry';
import { GlassKeyPress } from './GlassKeys';
import { listMoveOf, movedHighlight } from './GlassListKeys';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPlatter } from './GlassPlatter';
import { GlassPressable } from './GlassPressable';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { wheelRest, wheelRowLook } from './GlassWheel';

const { type } = GLASS_METRICS;

/** From one row's centre to the next. */
const ROW_STEP = GLASS_METRICS.space(8);
/** Height of the band the chosen row stands in. */
const BAND_HEIGHT = GLASS_METRICS.height.compact;
/** The chosen row and one on either side: how high every wheel is. */
export const WHEEL_PICKER_HEIGHT = ROW_STEP * 3;
/** How far past its first or last row the wheel is pulled, in rows. */
const MAX_OVERPULL = 0.6;

export interface GlassWheelPickerViewModel {
  options: readonly string[];
  selectedIndex: number;
  /** Called with the row the wheel comes to rest on, when that is another one. */
  onChange: (index: number) => void;
  /** What a screen reader says the choice is of. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassWheelPickerState {
  /** Where the finger holds the wheel, in rows; undefined while it rests on the selection. */
  held?: number;
}

/**
 * A wheel of a few rows that rolls under the finger, with the chosen one in a band across the
 * middle. A tap on the row above or below rolls to it, and with keyboard focus the up and down
 * arrows, Home and End do.
 *
 * It lies along the direction a page scrolls in. At its first row it leaves a drag down to the
 * page, and at its last a drag up. Every option is an element of its own, so it suits a list of
 * tens, as the minutes of an hour are; a longer one belongs in a `GlassSelect`.
 */
export class GlassWheelPicker extends StatefulComponent<GlassWheelPickerViewModel, GlassWheelPickerState> {
  state: GlassWheelPickerState = {};

  private readonly themeSource = new GlassThemeSource(this);
  private readonly keys = new GlassFocusKeys(press => this.onKey(press));
  private readonly tapHandlers: Array<() => void> = [];

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    direction: () =>
      this.viewModel.selectedIndex <= 0 ? 'up' : this.viewModel.selectedIndex >= this.lastIndex ? 'down' : undefined,
    enabled: () => this.viewModel.enabled !== false && this.lastIndex > 0,
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  private get lastIndex(): number {
    return this.viewModel.options.length - 1;
  }

  private onDragMove(sample: DragSample): void {
    const position = this.viewModel.selectedIndex - sample.deltaY / ROW_STEP;
    this.setState({ held: rubberBandClamp(position, 0, this.lastIndex, MAX_OVERPULL) });
  }

  /** Runs inside the settle animation, so the wheel rolls on to its row from where it was let go. */
  private onDragEnd(release: DragRelease): void {
    const { held } = this.state;
    this.setState({ held: undefined });
    if (held !== undefined) {
      this.choose(wheelRest(held, -release.flickY / ROW_STEP, this.viewModel.options.length));
    }
  }

  private choose(index: number): void {
    if (index !== this.viewModel.selectedIndex) {
      this.viewModel.onChange(index);
    }
  }

  /** A tap runs inside the row's tap animation, so the wheel rolls. */
  private tapHandler(index: number): () => void {
    return (this.tapHandlers[index] = this.tapHandlers[index] ?? ((): void => this.choose(index)));
  }

  /** A key pressed while the wheel has keyboard focus. */
  private onKey(press: GlassKeyPress): boolean {
    const move = listMoveOf(press);
    if (this.isDestroyed() || this.viewModel.enabled === false || this.drag.dragging || move === undefined) {
      return false;
    }
    const { options, selectedIndex } = this.viewModel;
    const next = movedHighlight(selectedIndex, move, options.length, () => true);
    if (next >= 0) {
      this.animate(GlassMotion.select, () => this.choose(next));
    }
    return true;
  }

  onRender(): void {
    const { options, selectedIndex, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const disabled = this.viewModel.enabled === false;
    const position = this.state.held ?? selectedIndex;
    const centred = wheelRest(position, 0, options.length);
    <view
      ref={this.keys}
      width="100%"
      height={WHEEL_PICKER_HEIGHT}
      opacity={disabled ? theme.disabledOpacity : undefined}
      touchEnabled={!disabled}
      accessibilityCategory="input"
      accessibilityNavigation="leaf"
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={options[selectedIndex] ?? ''}
      accessibilityStateDisabled={disabled ? true : undefined}
      {...this.drag.handlers}
    >
      <GlassPlatter
        position="absolute"
        left={0}
        top={(WHEEL_PICKER_HEIGHT - BAND_HEIGHT) / 2}
        width="100%"
        height={BAND_HEIGHT}
        borderRadius={pillRadius(BAND_HEIGHT)}
      />
      <view position="absolute" left={0} top={ROW_STEP} width="100%" height={options.length * ROW_STEP} translationY={-position * ROW_STEP}>
        {options.forEach((option, index) => {
          const { opacity, scale } = wheelRowLook(index - position);
          <GlassPressable
            key={`row-${index}`}
            position="absolute"
            left={0}
            top={index * ROW_STEP}
            width="100%"
            height={ROW_STEP}
            justifyContent="center"
            opacity={opacity}
            scaleX={scale}
            scaleY={scale}
            touchEnabled={opacity > 0}
            accessibilityNavigation="ignored"
            onTap={this.tapHandler(index)}
          >
            <label
              {...type.bodyStrong}
              value={option}
              textAlign="center"
              color={index === centred ? theme.primaryText : theme.secondaryText}
              numberOfLines={1}
              width="100%"
            />
          </GlassPressable>;
        })}
      </view>
    </view>;
  }
}
