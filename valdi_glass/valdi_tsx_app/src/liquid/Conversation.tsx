import { GlassScrolledEdges } from 'glass_kit/src/GlassEdgeFade';
import { GlassEdgeFadeScrim } from 'glass_kit/src/GlassEdgeFadeScrim';
import { GlassScrollActivity } from 'glass_kit/src/GlassInteraction';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassStore } from 'glass_kit/src/GlassStore';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { ChatEntry } from '../chat/ChatContent';
import { ChatFeed } from '../chat/ChatFeed';
import { PassagePulls } from '../chat/ChatPassage';
import { ChatPalette } from '../chat/ChatPalette';
import { Passage, ReadingMap } from '../chat/ReadingMap';
import { MARGIN } from './LiquidGeometry';

/** Where the reader is in the conversation. */
export interface ConversationPosition {
  offset: number;
  maxOffset: number;
  /** The passages of the page, from the top of the conversation. */
  passages: readonly Passage[];
  /** The passage under the eye. */
  read?: Passage;
}

/**
 * Where the reader is now. The conversation sets it and whoever goes by it subscribes. It changes
 * with every frame of a scroll, so it is nobody's view model or state who does not draw it: the
 * screen and all that floats over the page would render again for each of those frames.
 */
export class ConversationPlace extends GlassStore<ConversationPosition> {
  constructor() {
    super({ offset: 0, maxOffset: 0, passages: [] });
  }
}

/** What the owner of a conversation can have it do; filled in while it is shown. */
export interface ConversationHandle {
  jumpToEnd?: () => void;
}

export interface ConversationViewModel {
  /** Replaced, not changed, when a message is added. */
  entries: readonly ChatEntry[];
  palette: ChatPalette;
  height: number;
  /** Where the header ends, which the page starts under. */
  top: number;
  /** Room after the last message, for what floats over it. */
  contentEnd: number;
  /** Where the glass of the header ends: what scrolls under it is blurred. */
  headerEnd: number;
  /** The same for what floats over the end of the page: how high it is, and how far above the bottom, over a keyboard. */
  dockHeight: number;
  dockOffset: number;
  /** How far the window goes on beyond the page on each side. */
  outset: number;
  /** Opens at its first message instead of near its last. */
  fromTop?: boolean;
  pulls?: PassagePulls;
  handle?: ConversationHandle;
  /** Kept at where the reader is. */
  place: ConversationPlace;
}

/** How far above the newest message it opens, so that it can be moved both ways. */
const OPENING_DISTANCE = 460;
/** Within this of the end, a new message is scrolled to. */
const NEAR_END = 90;

/** Whether what was added holds something the reader said. */
export function readerSpoke(before: readonly ChatEntry[], after: readonly ChatEntry[]): boolean {
  return after.slice(before.length).some(entry => entry.kind === 'sent');
}

interface ConversationState {
  /** Something of the page is under the header, and under what floats over its end. */
  underHeader: boolean;
  underDock: boolean;
}

/** The page of messages, on the content layer, saying where the reader is. */
export class Conversation extends StatefulComponent<ConversationViewModel, ConversationState> {
  state: ConversationState = { underHeader: false, underDock: false };

  private readonly activity = new GlassScrollActivity(this);
  private readonly scroll = new ElementRef<ScrollViewInteractive>();
  private readonly map = new ReadingMap();
  private readonly tellSoon = new GlassTask(this);
  private readonly edges: GlassScrolledEdges = new GlassScrolledEdges(() => this.setState({ underHeader: this.edges.top, underDock: this.edges.bottom }));
  private contentHeight = 0;
  private offset = 0;
  private maxOffset = 0;
  private opening = true;
  /** The reader is taken along to what comes next: from sending something until they scroll. */
  private following = false;

  onCreate(): void {
    if (this.viewModel.handle) {
      this.viewModel.handle.jumpToEnd = () => this.scrollTo(this.maxOffset, true);
    }
  }

  private onDragStart = (): void => {
    this.following = false;
    this.activity.onDragStart();
  };
  private onScroll = (event: { y: number }): void => {
    this.activity.onScroll();
    this.moved(event.y);
  };
  private onScrollEnd = (event: { y: number }): void => {
    this.activity.onScrollEnd();
    this.moved(event.y);
  };

  private moved(offset: number): void {
    if (!this.opening && offset !== this.offset) {
      // Being taken along only goes down, so going back up is the reader's, with a wheel as with a
      // finger. Coming back from having been stretched past the end is not.
      if (offset < Math.min(this.offset, this.maxOffset)) {
        this.following = false;
      }
      this.offset = offset;
      this.tell();
    }
  }

  private tell(): void {
    const { height, place } = this.viewModel;
    const { offset, maxOffset } = this;
    this.edges.moved(offset);
    place.set({ offset, maxOffset, passages: this.map.all, read: this.map.readAt(offset, height) });
  }

  private scrollTo(y: number, animated: boolean): void {
    const element = this.scroll.single();
    // The offset it was last given is ignored, though the person may have scrolled away since.
    const contentOffsetY = element?.getAttribute('contentOffsetY') === y ? y + 0.01 : y;
    element?.setAttributes({ contentOffsetX: 0, contentOffsetY, contentOffsetAnimated: animated });
  }

  onViewModelUpdate(previous?: ConversationViewModel): void {
    if (previous !== undefined && readerSpoke(previous.entries, this.viewModel.entries)) {
      this.following = true;
    }
    if (previous?.height !== this.viewModel.height) {
      this.measure();
    }
  }

  private onContentSizeChange = (size: { height: number }): void => {
    this.contentHeight = size.height;
    this.measure();
  };

  private measure(): void {
    const { height, fromTop } = this.viewModel;
    if (height <= 0 || this.contentHeight <= 0) {
      return;
    }
    this.edges.sized({ content: this.contentHeight, viewport: height });
    const before = this.maxOffset;
    this.maxOffset = Math.max(0, this.contentHeight - height);
    if (this.opening) {
      this.opening = false;
      this.offset = fromTop ? 0 : Math.max(0, this.maxOffset - OPENING_DISTANCE);
      this.scrollTo(this.offset, false);
      this.tell();
    } else if (this.maxOffset !== before) {
      this.tell();
      if (this.maxOffset > before && (this.following || before - this.offset < NEAR_END)) {
        this.scrollTo(this.maxOffset, true);
      }
    }
  }

  // The passages are laid out one after another, and as a rule after the page has said where it opens.
  private onPassage = (passage: Passage): void => {
    this.map.place(passage);
    this.tellSoon.after(0, () => this.tell());
  };

  onRender(): void {
    const { entries, palette, top, contentEnd, pulls, headerEnd, dockHeight, dockOffset, outset } = this.viewModel;
    const { underHeader, underDock } = this.state;
    <OpticalView compositorLayer="content" position="absolute" left={0} top={0} width="100%" height="100%">
      <scroll
        ref={this.scroll}
        width="100%"
        height="100%"
        paddingTop={top + 16}
        paddingLeft={MARGIN}
        paddingRight={MARGIN}
        paddingBottom={contentEnd}
        showsVerticalScrollIndicator={false}
        bounces={true}
        cancelsTouchesOnScroll={true}
        onContentSizeChange={this.onContentSizeChange}
        onDragStart={this.onDragStart}
        onScroll={this.onScroll}
        onScrollEnd={this.onScrollEnd}
      >
        <ChatFeed entries={entries} palette={palette} onPassage={this.onPassage} pulls={pulls} />
      </scroll>
      {underHeader ? <GlassEdgeFadeScrim key="under header" edge="top" height={headerEnd} outset={outset} /> : undefined}
      {underDock ? <GlassEdgeFadeScrim key="under dock" edge="bottom" height={dockHeight} offset={dockOffset} outset={outset} /> : undefined}
    </OpticalView>;
  }
}
