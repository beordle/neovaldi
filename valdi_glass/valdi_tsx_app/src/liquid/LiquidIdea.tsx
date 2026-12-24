import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemFont } from 'valdi_core/src/SystemFont';
import { EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { ChatEntry } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { ConversationPlace, ConversationPosition } from './Conversation';
import { DROPS, LiquidDrops, LiquidDropsViewModel } from './LiquidDrops';
import { motherRect, Rect } from './LiquidGeometry';
import { DropRole } from './LiquidSurface';

/** What an idea is given: the page it floats over, and what it can do to it. */
export interface LiquidIdeaViewModel extends LiquidDropsViewModel {
  /** Where the reader is in the page: the same store for as long as the idea is shown. */
  place: ConversationPlace;
  say: (entry: ChatEntry) => void;
  jumpToEnd: () => void;
  /** Takes what is pulled out of the page, for as long as the idea is shown. */
  takePulls: (pulls: PassagePulls | undefined) => void;
}

export interface LiquidIdeaState {
  draft: string;
  editing: boolean;
}

const ACTION_SIZE = 36;

/**
 * An idea of what the fusing of glass can say in a chat with an agent. All of them have one
 * composer, the mother, at the bottom of the page; they differ in what comes out of it and
 * what goes back in.
 */
export abstract class LiquidIdea<
  State extends LiquidIdeaState,
  ViewModel extends LiquidIdeaViewModel = LiquidIdeaViewModel,
> extends LiquidDrops<State, ViewModel> {
  private readonly input = new ElementRef<TextFieldInteractive>();

  onCreate(): void {
    const { place } = this.viewModel;
    let last: ConversationPosition | undefined;
    const tell = (): void => {
      const before = last;
      last = place.current;
      this.onRead(last, before);
    };
    this.registerDisposable(place.subscribe(tell));
    tell();
  }

  /**
   * The reader is somewhere else in the page, or the page is longer. Called once without `before`
   * as the idea is created, so that it knows where a movement starts, and then in every frame of a
   * scroll. Renders nothing by itself: an idea changes its state when there is something to show.
   */
  protected onRead(_now: ConversationPosition, _before?: ConversationPosition): void {}

  protected get mother(): Rect {
    return motherRect(this.viewModel.stage);
  }

  /** What is sent with the button while nothing is written, so an idea can be tried with a tap. */
  protected abstract readonly sample: string;
  protected abstract onSend(text: string): void;

  private onDraftChange = (event: EditTextEvent): void => this.setState({ draft: event.text } as State);
  private onEditBegin = (): void => this.flow({ editing: true } as Partial<State>);
  private onEditEnd = (): void => this.flow({ editing: false } as Partial<State>);

  protected send = (): void => {
    const text = this.state.draft.trim() || this.sample;
    // The keyboard goes, as it would cover what happens next.
    this.input.setAttribute('focused', false);
    this.setState({ draft: '', editing: false } as State);
    this.onSend(text);
  };

  protected focus = (): void => this.input.setAttribute('focused', true);

  /**
   * The composer. `lead` is room kept before its text; `open` false leaves its round button alone.
   * Given `whole`, the composer is one button of that name, with no text and no round button.
   */
  protected renderMother(rect: Rect, placeholder: string, { lead = 18, whole, open = whole === undefined, onTap = this.send, icon, role = 'read' }: {
    lead?: number;
    whole?: string;
    open?: boolean;
    onTap?: () => void;
    icon?: GlassIconName;
    role?: DropRole;
  } = {}): void {
    const { palette, surfaces } = this.viewModel;
    const written = this.state.draft.trim().length > 0;
    const action = whole === undefined ? { width: ACTION_SIZE, height: ACTION_SIZE } : rect;
    <LiquidGlass
      key="mother"
      {...surfaces[role]}
      mergeGroup={DROPS}
      position="absolute"
      {...rect}
      borderRadius={pillRadius(rect.height)}
    >
      <textfield
        ref={this.input}
        position="absolute"
        left={lead}
        top={rect.height - 52}
        width={Math.max(0, rect.width - lead - ACTION_SIZE - 16)}
        height={52}
        opacity={open ? 1 : 0}
        touchEnabled={open}
        value={this.state.draft}
        placeholder={placeholder}
        placeholderColor={palette.dimInk}
        tintColor={palette.theme.accent}
        color={palette.ink}
        font={systemFont(17)}
        accessibilityLabel="要说的话"
        onChange={this.onDraftChange}
        onEditBegin={this.onEditBegin}
        onEditEnd={this.onEditEnd}
        onReturn={this.send}
      />
      <GlassPressable
        key={whole === undefined ? 'action' : 'whole'}
        position="absolute"
        right={whole === undefined ? 8 : 0}
        bottom={whole === undefined ? 8 : 0}
        width={action.width}
        height={action.height}
        borderRadius={pillRadius(Math.min(action.width, action.height))}
        {...touchArea(action.width, action.height)}
        backgroundColor={whole === undefined ? palette.action : undefined}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={whole ?? (!open ? '展开' : written ? '发送' : '试一下')}
        onTap={onTap}
      >
        <GlassIcon name={icon ?? (written ? 'arrowUp' : 'play')} size={whole === undefined ? 20 : 24} color={whole === undefined ? palette.onAction : palette.ink} />
      </GlassPressable>
    </LiquidGlass>;
  }
}
