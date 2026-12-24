import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassMaterial } from './GlassAttributes';
import { GlassCommand, GlassCommandGroup, GlassCommandPlace, placeCommands, rankCommands } from './GlassCommands';
import { GlassFocusGroup } from './GlassFocusGroup';
import { GlassIcon } from './GlassIcon';
import { GlassKeyboard, GlassKeyboardProvider } from './GlassKeyboard';
import { GlassKeyPress, glassKeys } from './GlassKeys';
import { GlassListMove, listMoveOf, movedHighlight } from './GlassListKeys';
import { GlassListScroll } from './GlassListScroll';
import { GlassMaterials } from './GlassMaterials';
import { GlassMenuRow } from './GlassMenuRow';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassOverlay } from './GlassOverlay';
import { GlassPlatter } from './GlassPlatter';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing, type } = GLASS_METRICS;

const FIELD_HEIGHT = height.control;
const HEADING_HEIGHT = height.pill;
/** From the top of one row to the top of the next. */
const ROW_STEP = height.menuRow + spacing.rowGap;
const ICON_SIZE = 18;
/** The space the palette keeps to the sides of the screen, and to the keyboard. */
const MARGIN = spacing.gap * 2;
const DEFAULT_WIDTH = GLASS_METRICS.space(140);
const DEFAULT_HEIGHT = GLASS_METRICS.space(105);
const DEFAULT_TOP = GLASS_METRICS.space(20);
const DEFAULT_MAX_RESULTS = 50;
/** The field and two rows: what the keyboard always leaves of the palette. */
const LEAST_HEIGHT = GLASS_METRICS.space(40);

export interface GlassCommandPaletteViewModel {
  open: boolean;
  /** Called on a tap outside, on Escape, and before a command is run. */
  onDismiss: () => void;
  commands: readonly GlassCommand[];
  /** Shown in the empty field, and what a screen reader calls it. */
  placeholder: string;
  /** Said in place of the list when no command answers the query. */
  emptyMessage: string;
  /** The most commands listed at once, the best ones; the query finds the others. Defaults to 50. */
  maxResults?: number;
  /** The space between the top of the screen and the palette. Defaults to 80. */
  top?: number;
  /** The space it keeps to the bottom of the screen. Defaults to 16. */
  bottom?: number;
  /** Its size where the screen has room for it. Defaults to 560 by 420. */
  width?: number;
  height?: number;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A search field over the list of everything the app can do. It takes the screen, begins with
 * the caret in the field, and lists the commands that answer what is typed, the best first
 * (`rankCommands`); Return runs the highlighted one.
 *
 * It follows `open`, as every surface on `GlassOverlay` does: change it inside
 * `animate(GlassMotion.open | dismiss, ...)`, and mount the palette as the last child of the
 * element it is to cover. It begins empty each time it opens.
 */
export class GlassCommandPalette extends Component<GlassCommandPaletteViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  /** Another number for each time it opens, so that what was typed the last time is gone. */
  private serial = 0;

  onViewModelUpdate(previous?: GlassCommandPaletteViewModel): void {
    if (this.viewModel.open && previous?.open !== true) {
      this.serial++;
    }
  }

  onRender(): void {
    const { open, onDismiss } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement="top"
      edgeInset={this.viewModel.top ?? DEFAULT_TOP}
      scrimColor={theme.modalScrim}
    >
      {this.serial > 0 ? <CommandPanel key={`panel${this.serial}`} palette={this.viewModel} theme={theme} /> : undefined}
    </GlassOverlay>;
  }
}

interface CommandPanelViewModel {
  palette: Readonly<GlassCommandPaletteViewModel>;
  theme: GlassTheme;
}

interface CommandPanelState {
  query: string;
  /** The command the arrows are on; undefined for the best one, where every query begins. */
  highlighted?: string;
}

/** The palette's surface, for one time it is open: it has the query and the highlight. */
class CommandPanel extends StatefulComponent<CommandPanelViewModel, CommandPanelState> {
  state: CommandPanelState = { query: '' };

  private readonly keyboard = new GlassStoreReader<GlassKeyboard | undefined>(this, GlassKeyboardProvider);
  private readonly field = new ElementRef<TextFieldInteractive>();
  private readonly scroll = new GlassListScroll(this);
  private begun = false;
  private ended = false;

  // What the last commands and query came to, so that a move of the highlight ranks nothing.
  private rankedCommands?: readonly GlassCommand[];
  private rankedQuery?: string;
  private rankedLimit?: number;
  private groups: readonly GlassCommandGroup[] = [];
  private places: readonly GlassCommandPlace[] = [];

  /** Keyboard focus that Tab has taken into the list is on a row; the arrows take it, and the highlight, to another. */
  private readonly rows: GlassFocusGroup = new GlassFocusGroup((index, press) => {
    const move = listMoveOf(press);
    if (move === undefined) {
      return false;
    }
    const next = this.moveHighlight(move, index);
    if (next >= 0) {
      this.rows.focus(next);
    }
    return true;
  });

  onCreate(): void {
    // Each panel is one time the palette is open, and an overlay's keys are asked for as it opens.
    this.registerDisposable(glassKeys.handle(this.onKey, { whileEditing: true }));
  }

  onViewModelUpdate(): void {
    if (!this.viewModel.palette.open && !this.ended) {
      this.ended = true;
      // The keyboard does not stay up over a palette that is leaving.
      this.field.single()?.setAttribute('focused', false);
    }
  }

  private rank(): void {
    const { commands, maxResults } = this.viewModel.palette;
    const { query } = this.state;
    const limit = maxResults ?? DEFAULT_MAX_RESULTS;
    if (commands !== this.rankedCommands || query !== this.rankedQuery || limit !== this.rankedLimit) {
      this.rankedCommands = commands;
      this.rankedQuery = query;
      this.rankedLimit = limit;
      this.groups = rankCommands(commands, query, limit);
      this.places = placeCommands(this.groups, HEADING_HEIGHT, ROW_STEP);
    }
  }

  private usable = (index: number): boolean => this.places[index].command.enabled !== false;

  /** The highlighted command's place in the list; -1 when none can be run. */
  private highlightedPlace(): number {
    this.rank();
    const { highlighted } = this.state;
    const kept = highlighted === undefined ? -1 : this.places.findIndex(place => place.command.id === highlighted);
    return kept >= 0 && this.usable(kept) ? kept : movedHighlight(-1, 'first', this.places.length, this.usable);
  }

  private run(command: GlassCommand): void {
    if (!this.viewModel.palette.open || command.enabled === false) {
      return;
    }
    this.animate(GlassMotion.dismiss, () => {
      // Closed first, so that a command may open something in its place.
      this.viewModel.palette.onDismiss();
      command.onRun();
    });
  }

  private runHighlighted(): void {
    const place = this.places[this.highlightedPlace()];
    if (place !== undefined) {
      this.run(place.command);
    }
  }

  /** Moves the highlight from the command at the place `from`. Returns where it is, or -1 when none can be run. */
  private moveHighlight(move: GlassListMove, from: number): number {
    const next = movedHighlight(from, move, this.places.length, this.usable);
    const place = this.places[next];
    if (place !== undefined) {
      this.setState({ highlighted: place.command.id });
      // With the first row its heading comes into view.
      this.scroll.show(next === 0 ? 0 : place.top, next === 0 ? place.top + height.menuRow : height.menuRow);
    }
    return next;
  }

  private onKey = (press: GlassKeyPress): boolean => {
    if (this.isDestroyed() || !this.viewModel.palette.open || press.modified) {
      return false;
    }
    const move = listMoveOf(press);
    if (move !== undefined) {
      this.moveHighlight(move, this.highlightedPlace());
      return true;
    }
    if (press.key === 'Enter') {
      this.runHighlighted();
      return true;
    }
    return false;
  };

  private onChange = (event: EditTextEvent): void => {
    if (event.text !== this.state.query) {
      this.setState({ query: event.text, highlighted: undefined });
      this.scroll.scrollTo(0);
    }
  };

  private onReturn = (): void => this.runHighlighted();

  /** How high the palette may be with the keyboard up, so that the keyboard covers none of it. */
  private maxHeight(top: number): number | undefined {
    const keyboard = this.keyboard.read();
    return keyboard === undefined ? undefined : Math.max(LEAST_HEIGHT, keyboard.top - top - MARGIN);
  }

  onRender(): void {
    const { palette, theme } = this.viewModel;
    if (!this.begun) {
      this.begun = true;
      this.renderer.onRenderComplete(() => {
        if (!this.isDestroyed() && this.viewModel.palette.open) {
          this.field.single()?.setAttribute('focused', true);
        }
      });
    }
    const highlighted = this.highlightedPlace();
    <layout
      width="100%"
      maxWidth={(palette.width ?? DEFAULT_WIDTH) + MARGIN * 2}
      height={palette.height ?? DEFAULT_HEIGHT}
      maxHeight={this.maxHeight(palette.top ?? DEFAULT_TOP)}
      flexShrink={1}
      flexDirection="column"
      paddingLeft={MARGIN}
      paddingRight={MARGIN}
      marginBottom={palette.bottom ?? MARGIN}
    >
      <LiquidGlass
        {...GlassMaterials.modal}
        width="100%"
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        borderRadius={radius.panel}
        glassTint={theme.panelTint}
        glassMaterial={palette.glassMaterial}
        flexDirection="column"
        paddingLeft={spacing.menuPadding}
        paddingRight={spacing.menuPadding}
        paddingTop={spacing.menuPadding}
        paddingBottom={spacing.menuPadding}
      >
        {this.renderField(palette, theme)}
        {this.places.length === 0 ? (
          <view key="empty" flexGrow={1} justifyContent="center" alignItems="center">
            <label {...type.body} value={palette.emptyMessage} color={theme.secondaryText} />
          </view>
        ) : (
          <scroll
            key="results"
            ref={this.scroll.ref}
            {...this.scroll.handlers}
            width="100%"
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            bounces={false}
          >
            {this.renderResults(this.places[highlighted]?.command, theme)}
          </scroll>
        )}
      </LiquidGlass>
    </layout>;
  }

  /** The field is a recess of the palette's glass: a `GlassTextField` is glass, which would not read on it. */
  private renderField(palette: Readonly<GlassCommandPaletteViewModel>, theme: GlassTheme): void {
    <GlassPlatter
      key="field"
      width="100%"
      height={FIELD_HEIGHT}
      borderRadius={pillRadius(FIELD_HEIGHT)}
      marginBottom={spacing.gap}
      flexDirection="row"
      alignItems="center"
      paddingLeft={spacing.tilePadding}
      paddingRight={spacing.tilePadding}
    >
      <GlassIcon name="search" size={ICON_SIZE} color={theme.secondaryText} marginRight={spacing.gap} />
      <textfield
        ref={this.field}
        value={this.state.query}
        placeholder={palette.placeholder}
        placeholderColor={theme.secondaryText}
        tintColor={theme.accent}
        font={type.input.font}
        color={theme.primaryText}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={FIELD_HEIGHT}
        contentType="noSuggestions"
        returnKeyText="go"
        accessibilityLabel={palette.placeholder}
        // The palette closes when a command runs; where none answers, the person types on.
        closesWhenReturnKeyPressed={false}
        onChange={this.onChange}
        onReturn={this.onReturn}
      />
    </GlassPlatter>;
  }

  private renderResults(highlighted: GlassCommand | undefined, theme: GlassTheme): void {
    let place = 0;
    this.groups.forEach(group => {
      if (group.title !== undefined) {
        <view key={`heading-${group.title}`} height={HEADING_HEIGHT} justifyContent="center" paddingLeft={spacing.tilePadding}>
          <label {...type.captionStrong} value={group.title} color={theme.secondaryText} />
        </view>;
      }
      group.commands.forEach(command => {
        <GlassMenuRow
          key={`command-${command.id}`}
          title={command.title}
          icon={command.icon}
          detail={command.detail}
          enabled={command.enabled}
          highlighted={command === highlighted}
          marginBottom={spacing.rowGap}
          elementRef={this.rows.item(place++)}
          theme={theme}
          onTap={() => this.run(command)}
        />;
      });
    });
  }
}
