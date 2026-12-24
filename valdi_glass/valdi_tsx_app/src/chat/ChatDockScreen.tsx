import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassScrollActivity } from 'glass_kit/src/GlassInteraction';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass, MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { CHAT_TABS, ChatEntry, demoReply } from './ChatContent';
import { ChatDock } from './ChatDock';
import { ChatFeed } from './ChatFeed';
import { chatPalette } from './ChatPalette';
import { DOCK_MARGIN, DockForm, DockScrollLatch, DockSpace, dockLayout } from './DockForm';

/** What a host tells the screen about the surface: the part of the gallery root's view model it uses. */
export interface ChatDockScreenViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardInset?: number;
}

interface ChatDockScreenState {
  width: number;
  /** The rows of the dock as the conversation's movement has them. While editing, it is neither. */
  merged: boolean;
  editing: boolean;
  /** The host's `keyboardInset`, kept here so that the dock travels to it. */
  keyboardInset: number;
  tab: number;
  dark: boolean;
  slow: boolean;
  /** What was said here since the screen was opened, after the first tab's own messages. */
  said: readonly ChatEntry[];
  awayFromEnd: boolean;
  unseen: number;
}

/** A window wider than a phone shows the conversation in a column of this width. */
const COLUMN_WIDTH = 430;
const HEADER_SIZE = 46;
const ORB_SIZE = 62;
const FADE_HEIGHT = 44;
/** The conversation is away from its end once this much of it is below the screen. */
const AWAY_DISTANCE = 60;
/** How far above the newest message the conversation opens, so that it can be moved both ways. */
const OPENING_DISTANCE = 460;
const REPLY_DELAY_MS = 900;
/** Slow motion: the same springs, five times as slow. */
const SLOWNESS = 5;

/** `spring` run `slowness` times as slow along the same path. */
function slowed(spring: SpringAnimationOptions, slowness: number): SpringAnimationOptions {
  return { ...spring, stiffness: spring.stiffness / (slowness * slowness), damping: spring.damping / slowness };
}

/**
 * A chat whose composer and tab bar become one row while older messages are read, and two again
 * on the way back.
 *
 * The screen owns the one thing the effect depends on, the form of the dock, and changes it in
 * one place inside one spring. `DockScrollLatch` says when, `dockLayout` says where everything
 * goes, and `ChatDock` draws it.
 *
 * @Component
 */
export class ChatDockScreen extends StatefulComponent<ChatDockScreenViewModel, ChatDockScreenState> {
  state: ChatDockScreenState = {
    width: 0,
    merged: false,
    editing: false,
    keyboardInset: 0,
    tab: 0,
    dark: false,
    slow: false,
    said: [],
    awayFromEnd: false,
    unseen: 1,
  };

  private readonly themeStore = new GlassThemeStore(chatPalette(false).theme);
  private readonly activity = new GlassScrollActivity(this);
  private readonly reply = new GlassTask(this);
  private readonly scroll = new ElementRef<ScrollViewInteractive>();
  /** The reader is taken along to what comes next: from sending something until they scroll. */
  private following = false;
  private latch = new DockScrollLatch();
  // Where the conversation is, which no part of the picture is drawn from.
  private viewportHeight = 0;
  private contentHeight = 0;
  private offset = 0;
  /** Whether the conversation has still to be put where it opens, which its size is needed for. */
  private opening = true;

  // --- The form of the dock ---

  private get form(): DockForm {
    const { editing, merged } = this.state;
    return editing ? 'editing' : merged ? 'merged' : 'stacked';
  }

  private move(spring: SpringAnimationOptions, change: Partial<ChatDockScreenState>): void {
    this.animate(this.state.slow ? slowed(spring, SLOWNESS) : spring, () => {
      this.setState(change);
    });
  }

  private setMerged(merged: boolean): void {
    if (merged !== this.state.merged) {
      this.move(merged ? GlassMotion.dismiss : GlassMotion.settle, { merged });
    }
  }

  /** Changes the form for another reason than scrolling, which is counted anew from here. */
  private takeForm(merged: boolean): void {
    this.latch.settle(merged);
    this.setMerged(merged);
  }

  private onExpand = (): void => this.takeForm(false);
  private onToggleForm = (): void => this.takeForm(!this.state.merged);

  private onEditingChange = (editing: boolean): void => {
    // Editing ends in two rows, wherever the conversation was moved to meanwhile.
    this.latch.settle(false);
    this.move(GlassMotion.settle, { editing, merged: false });
  };

  // --- The conversation ---

  private get maxOffset(): number {
    return Math.max(0, this.contentHeight - this.viewportHeight);
  }

  private onScroll = (event: { y: number }): void => {
    this.activity.onScroll();
    this.moved(event.y);
  };

  private onScrollEnd = (event: { y: number }): void => {
    this.activity.onScrollEnd();
    this.moved(event.y);
  };

  private moved(y: number): void {
    this.offset = y;
    if (this.opening) {
      return;
    }
    const form = this.latch.moved(y, this.maxOffset);
    if (!this.state.editing) {
      this.setMerged(form === 'merged');
    }
    this.noteDistance();
  }

  private noteDistance(): void {
    const below = this.maxOffset - this.offset;
    const awayFromEnd = below > AWAY_DISTANCE;
    if (awayFromEnd !== this.state.awayFromEnd) {
      this.move(GlassMotion.dismiss, { awayFromEnd, unseen: awayFromEnd ? this.state.unseen : 0 });
    }
  }

  private scrollTo(y: number, animated: boolean): void {
    const element = this.scroll.single();
    // The offset it was last given is ignored, though the person may have scrolled away since.
    const contentOffsetY = element?.getAttribute('contentOffsetY') === y ? y + 0.01 : y;
    element?.setAttributes({ contentOffsetX: 0, contentOffsetY, contentOffsetAnimated: animated });
  }

  private onDragStart = (): void => {
    this.following = false;
    this.activity.onDragStart();
  };

  private onJumpToEnd = (): void => this.scrollTo(this.maxOffset, true);

  private onViewportLayout = (frame: ElementFrame): void => {
    this.viewportHeight = frame.height;
    this.settleOpening();
  };

  private onContentSizeChange = (size: { height: number }): void => {
    const grew = size.height > this.contentHeight;
    const wasAtEnd = this.maxOffset - this.offset <= AWAY_DISTANCE;
    this.contentHeight = size.height;
    if (this.opening) {
      this.settleOpening();
    } else if (grew && (this.following || wasAtEnd)) {
      this.scrollTo(this.maxOffset, true);
    }
  };

  private settleOpening(): void {
    if (!this.opening || this.viewportHeight <= 0 || this.contentHeight <= 0) {
      return;
    }
    this.opening = false;
    const y = this.state.tab === 0 ? Math.max(0, this.maxOffset - OPENING_DISTANCE) : 0;
    this.offset = y;
    this.latch.moved(y, this.maxOffset);
    this.scrollTo(y, false);
    this.noteDistance();
  }

  private onSelectTab = (tab: number): void => {
    if (tab === this.state.tab) {
      return;
    }
    // Another conversation: its scroll is another element, which opens at its own place.
    this.latch = new DockScrollLatch();
    this.opening = true;
    this.contentHeight = 0;
    this.offset = 0;
    this.move(GlassMotion.select, { tab, unseen: 0 });
  };

  private onSend = (text: string): void => {
    this.following = true;
    this.say({ kind: 'sent', text });
    this.reply.after(REPLY_DELAY_MS, () => this.say(demoReply()));
  };

  private say(entry: ChatEntry): void {
    if (this.state.tab !== 0) {
      this.onSelectTab(0);
    }
    this.setState({ said: [...this.state.said, entry] });
  }

  // --- The rest of the screen ---

  private onToggleDark = (): void => {
    const dark = !this.state.dark;
    this.move(GlassMotion.dismiss, { dark });
    this.themeStore.set(chatPalette(dark).theme);
  };

  private onToggleSlow = (): void => this.setState({ slow: !this.state.slow });

  private onRootLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width) {
      this.setState({ width: frame.width });
    }
  };

  onViewModelUpdate(): void {
    const keyboardInset = this.viewModel?.keyboardInset ?? 0;
    if (keyboardInset !== this.state.keyboardInset) {
      this.move(GlassMotion.settle, { keyboardInset });
    }
  }

  onRender(): void {
    const { width, tab, dark, said } = this.state;
    const palette = chatPalette(dark);
    const top = Math.max(16, (this.viewModel?.safeAreaTop ?? 0) + 8);
    const space: DockSpace = {
      width: Math.min(width, COLUMN_WIDTH),
      bottomInset: this.viewModel?.safeAreaBottom ?? 0,
      keyboardInset: this.state.keyboardInset,
    };
    const dockTop = dockLayout(this.form, space).top;
    // The end of the conversation clears the dock at its highest, so its length never depends on the form.
    const contentEnd = dockLayout('stacked', space).top + 16;
    const entries = tab === 0 && said.length > 0 ? [...CHAT_TABS[0].entries, ...said] : CHAT_TABS[tab].entries;
    <GlassThemeProvider value={this.themeStore}>
      <view width="100%" height="100%" alignItems="center" onLayout={this.onRootLayout}>
        <MeshGradient
          compositorLayer="background"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          meshColors={palette.theme.wallpaper}
        />
        <layout width="100%" maxWidth={COLUMN_WIDTH} height="100%">
          <OpticalView compositorLayer="content" position="absolute" left={0} top={0} width="100%" height="100%">
            <scroll
              key={`conversation-${tab}`}
              ref={this.scroll}
              width="100%"
              height="100%"
              paddingTop={top + ORB_SIZE + 16}
              paddingLeft={DOCK_MARGIN}
              paddingRight={DOCK_MARGIN}
              paddingBottom={contentEnd}
              showsVerticalScrollIndicator={false}
              bounces={true}
              cancelsTouchesOnScroll={true}
              onLayout={this.onViewportLayout}
              onContentSizeChange={this.onContentSizeChange}
              onDragStart={this.onDragStart}
              onScroll={this.onScroll}
              onScrollEnd={this.onScrollEnd}
            >
              <ChatFeed entries={entries} palette={palette} />
            </scroll>
            {/* The conversation fades into the page under the bars, so what is on their glass reads. */}
            <OpticalView
              position="absolute"
              left={0}
              top={0}
              width="100%"
              height={top + ORB_SIZE}
              backgroundColor={palette.page}
              backgroundColorEnd={palette.pageClear}
              touchEnabled={false}
            />
            <OpticalView
              position="absolute"
              left={0}
              bottom={dockTop - FADE_HEIGHT}
              width="100%"
              height={FADE_HEIGHT}
              backgroundColor={palette.pageClear}
              backgroundColorEnd={palette.pageFaded}
              touchEnabled={false}
            />
            <view
              position="absolute"
              left={0}
              bottom={0}
              width="100%"
              height={Math.max(0, dockTop - FADE_HEIGHT)}
              backgroundColor={palette.pageFaded}
              touchEnabled={false}
            />
          </OpticalView>
          <OpticalView compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
            {this.renderHeader(top)}
            {width > 0 ? (
              <ChatDock
                form={this.form}
                space={space}
                palette={palette}
                tabs={CHAT_TABS}
                selectedTab={tab}
                dark={dark}
                awayFromEnd={this.state.awayFromEnd}
                unseen={this.state.unseen}
                onSelectTab={this.onSelectTab}
                onExpand={this.onExpand}
                onToggleDark={this.onToggleDark}
                onJumpToEnd={this.onJumpToEnd}
                onEditingChange={this.onEditingChange}
                onSend={this.onSend}
              />
            ) : undefined}
          </OpticalView>
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
  }

  /** Slow motion on the left, the mark in the middle, and the dock's form by hand on the right. */
  private renderHeader(top: number): void {
    const { slow, dark, merged } = this.state;
    const palette = chatPalette(dark);
    const button = {
      ...GlassMaterials.chrome,
      glassTint: palette.theme.chromeTint,
      height: HEADER_SIZE,
      borderRadius: pillRadius(HEADER_SIZE),
      justifyContent: 'center' as const,
      alignItems: 'center' as const,
    };
    <layout
      position="absolute"
      left={DOCK_MARGIN}
      right={DOCK_MARGIN}
      top={top}
      height={ORB_SIZE}
      flexDirection="row"
      alignItems="center"
      justifyContent="space-between"
    >
      <LiquidGlass {...button} width={64} accessibilityLabel={slow ? '恢复原速' : '慢放动画'} onTap={this.onToggleSlow}>
        <label value={slow ? '0.2×' : '1×'} font={systemBoldFont(15)} color={slow ? palette.mark : palette.ink} />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.chrome}
        glassTint={palette.theme.chromeTint}
        width={ORB_SIZE}
        height={ORB_SIZE}
        borderRadius={pillRadius(ORB_SIZE)}
        justifyContent="center"
        alignItems="center"
      >
        <view width={22} height={22} borderRadius={11} backgroundColor={palette.mark} />
      </LiquidGlass>
      <LiquidGlass {...button} width={64} accessibilityLabel={merged ? '展开底栏' : '合并底栏'} onTap={this.onToggleForm}>
        <GlassIcon name={merged ? 'chevronUp' : 'chevronDown'} size={22} color={palette.ink} />
      </LiquidGlass>
    </layout>;
  }
}
