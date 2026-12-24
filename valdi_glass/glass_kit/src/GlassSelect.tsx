import { Component } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassAnchor, anchorOfTap } from './GlassAnchor';
import { followHostFocus } from './GlassFocus';
import { GlassFocusKeys } from './GlassFocusKeys';
import { GlassIcon } from './GlassIcon';
import { GlassKeyPress } from './GlassKeys';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
import { GlassSelectOption, GlassSelectPresentation, GlassSelectProvider, GlassSelectSource, GlassSelectStore } from './GlassSelectStore';
import { GlassStoreReader, watchPartAway } from './GlassStore';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, spacing, type } = GLASS_METRICS;
const FIELD_HEIGHT = height.control;
const ICON_SIZE = 16;

export interface GlassSelectViewModel {
  options: readonly GlassSelectOption[];
  /** The `id` of the chosen option. Leave out while nothing is chosen. */
  value?: string;
  /** Called with the `id` of the option chosen, and only when that is another one. */
  onChange: (id: string) => void;
  /** Shown while nothing is chosen. */
  placeholder?: string;
  /** What the select is for, as a screen reader says it: the field itself shows only the choice. */
  accessibilityLabel: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Defaults to `'100%'`. */
  width?: number | string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. The list takes the theme around the host. */
  theme?: GlassTheme;
}

/**
 * A field that shows a choice and opens a list to make another. It is flat, for a glass surface;
 * the list is a surface of its own that hangs from the field, over the screen.
 *
 * The app creates one `GlassSelectStore`, provides it with `GlassSelectProvider`, and puts one
 * `GlassSelectHost` at the root, inside that provider, which shows the list of whichever select
 * is open. Without a provider around it the field shows its choice and opens nothing.
 *
 * The up and down arrows open the list from the focused field, as Enter and Space do. In the
 * list the arrows, Home and End move a highlight past the options out of use, typing finds an
 * option, Enter and Space choose and Escape closes.
 */
export class GlassSelect extends Component<GlassSelectViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly lists = new GlassStoreReader<GlassSelectPresentation | undefined, GlassSelectStore>(this, GlassSelectProvider);
  private readonly keys = new GlassFocusKeys(press => this.onKey(press));
  private size = { width: 0, height: FIELD_HEIGHT };
  /** The store this has been given to, once a list has been opened from here. */
  private store?: GlassSelectStore;

  private readonly source: GlassSelectSource = {
    onChoose: id => {
      if (!this.isDestroyed() && id !== this.viewModel.value) {
        this.viewModel.onChange(id);
      }
    },
  };

  onCreate(): void {
    // Where a key opens the list from is where the focus ring is.
    followHostFocus();
  }

  onViewModelUpdate(): void {
    const { options, value } = this.viewModel;
    if (this.viewModel.enabled === false) {
      this.store?.dismiss(this.source);
    } else {
      this.store?.update(this.source, options, value);
    }
  }

  onDestroy(): void {
    this.store?.dismiss(this.source);
  }

  private open(anchor: GlassAnchor): void {
    if (this.store === undefined) {
      // Asked for when the list is first opened. From then on the reader renders the field
      // again as the list changes; a select nobody opens follows nothing.
      const { store } = this.lists;
      if (store === undefined) {
        return;
      }
      this.store = store;
      watchPartAway(this, () => store.dismiss(this.source));
    }
    this.store.present(this.source, anchor, this.viewModel.options, this.viewModel.value);
  }

  /** This select's list while it is open. */
  private get list(): GlassSelectPresentation | undefined {
    return this.store?.isOpenFor(this.source) ? this.store.current : undefined;
  }

  private onLayout = (frame: ElementFrame): void => {
    this.size = { width: frame.width, height: frame.height };
  };

  private onTap = (event: TouchEvent): void => this.open(anchorOfTap(event, this.size));

  private onKey(press: GlassKeyPress): boolean {
    if (this.isDestroyed() || this.viewModel.enabled === false || this.list !== undefined || press.modified) {
      return false;
    }
    if (press.key !== 'ArrowDown' && press.key !== 'ArrowUp') {
      return false;
    }
    const frame = followHostFocus().current;
    if (frame !== undefined) {
      this.open({ x: frame.x, y: frame.y, width: frame.width, height: frame.height });
    }
    return true;
  }

  onRender(): void {
    const { options, value, placeholder, accessibilityLabel, width } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const list = this.list;
    const highlighted = list?.options[list.highlighted]?.title;
    const chosen = options.find(option => option.id === value);
    <GlassPressable
      width={width ?? '100%'}
      height={FIELD_HEIGHT}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      backgroundColor={theme.controlFill}
      flexDirection="row"
      alignItems="center"
      paddingLeft={spacing.cardPadding}
      paddingRight={spacing.cardPadding}
      elementRef={this.keys}
      // The host presses a focused button on Enter and Space, and a button its own list covers
      // cannot be pressed: the key would be lost. The keys of an `input` that edits no text are
      // the control's, so while the list is open the field is one, and its value is the
      // highlighted option.
      accessibilityCategory={list !== undefined ? 'input' : 'button'}
      accessibilityLabel={accessibilityLabel}
      accessibilityValue={highlighted ?? chosen?.title ?? placeholder ?? ''}
      enabled={this.viewModel.enabled}
      onLayout={this.onLayout}
      onTap={this.onTap}
    >
      {chosen?.icon !== undefined ? (
        <GlassIcon name={chosen.icon} size={ICON_SIZE} color={theme.primaryText} marginRight={spacing.gap} />
      ) : undefined}
      <label
        {...type.item}
        value={chosen?.title ?? placeholder ?? ''}
        color={chosen === undefined ? theme.secondaryText : theme.primaryText}
        numberOfLines={1}
        flexGrow={1}
        flexShrink={1}
      />
      <GlassIcon
        name="chevronDown"
        size={ICON_SIZE}
        color={theme.secondaryText}
        marginLeft={spacing.gap}
        rotation={list !== undefined ? Math.PI : 0}
      />
    </GlassPressable>;
  }
}
