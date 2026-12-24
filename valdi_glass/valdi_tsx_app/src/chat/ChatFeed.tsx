import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ChatBlock, ChatEntry } from './ChatContent';
import { ChatPalette } from './ChatPalette';
import { Passage } from './ReadingMap';
import { ChatPassage, PassagePulls } from './ChatPassage';

const TEXT_FONT = systemFont(15);
const STRONG_FONT = systemBoldFont(15);
const LINE_HEIGHT = 1.28;
const BADGE = 36;

const PICTURE_HEIGHT = 168;

export interface ChatFeedViewModel {
  /** Replaced, not changed, when a message is added. */
  entries: readonly ChatEntry[];
  palette: ChatPalette;
  /** The passage pointed out as the one being read. */
  readKey?: string;
  /** A passage was laid out, or moved. */
  onPassage?: (passage: Passage) => void;
  /** Given, a passage can be pulled out of the page sideways, or picked with a tap. */
  pulls?: PassagePulls;
}

/** The messages of a conversation, oldest first. */
export class ChatFeed extends Component<ChatFeedViewModel> {
  // A passage is a block of a card, laid out in the card, and the card in the conversation.
  private readonly entryTops = new Map<number, number>();
  private readonly blockTops = new Map<string, { entry: number; title: string; top: number }>();

  private onEntryLayout(entry: number, frame: ElementFrame): void {
    this.entryTops.set(entry, frame.y);
    this.blockTops.forEach((block, key) => {
      if (block.entry === entry) {
        this.report(key);
      }
    });
  }

  private onBlockLayout(entry: number, key: string, title: string, frame: ElementFrame): void {
    this.blockTops.set(key, { entry, title, top: frame.y });
    this.report(key);
  }

  private report(key: string): void {
    const block = this.blockTops.get(key);
    const entryTop = block && this.entryTops.get(block.entry);
    if (block !== undefined && entryTop !== undefined) {
      this.viewModel.onPassage?.({ key, title: block.title, y: entryTop + block.top });
    }
  }

  onRender(): void {
    this.viewModel.entries.forEach((entry, index) => {
      <layout key={`entry-${index}`} width="100%" onLayout={frame => this.onEntryLayout(index, frame)}>
        {this.renderEntry(entry, index)}
      </layout>;
    });
  }

  private renderEntry(entry: ChatEntry, entryIndex: number): void {
    const { palette } = this.viewModel;
    switch (entry.kind) {
      case 'time':
        <label value={entry.text} font={systemBoldFont(13)} color={palette.dimInk} marginLeft={6} marginTop={10} marginBottom={10} />;
        return;
      case 'sent':
        <view
          alignSelf="flex-end"
          maxWidth="80%"
          backgroundColor={palette.action}
          borderRadius={21}
          padding={11}
          paddingLeft={17}
          paddingRight={17}
          marginBottom={14}
        >
          {entry.about !== undefined ? (
            <label value={`↳ ${entry.about}`} font={systemFont(12)} color={palette.onAction} marginBottom={3} />
          ) : undefined}
          <label value={entry.text} font={STRONG_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={palette.onAction} />
        </view>;
        return;
      case 'picture':
        this.renderPicture(entry.caption);
        return;
      case 'card':
        <LiquidGlass
          {...GlassMaterials.card}
          glassTint={palette.theme.surfaceTint}
          width="100%"
          borderRadius={GLASS_METRICS.radius.card}
          padding={12}
          marginBottom={14}
        >
          <layout flexDirection="row" alignItems="center" marginBottom={10}>
            <view width={BADGE} height={BADGE} borderRadius={11} backgroundColor={palette.action} justifyContent="center" alignItems="center">
              <GlassIcon name={entry.icon} size={20} color={palette.onAction} />
            </view>
            <layout flexGrow={1} flexShrink={1} flexBasis={0} marginLeft={11}>
              <label value={entry.title} font={systemBoldFont(17)} numberOfLines={0} color={palette.ink} />
              {entry.meta !== undefined ? (
                <label value={entry.meta} font={systemFont(12)} color={palette.dimInk} marginTop={2} />
              ) : undefined}
            </layout>
          </layout>
          {entry.blocks.forEach((block, index) =>
            this.renderBlock(block, index === entry.blocks.length - 1, entryIndex, `${entryIndex}-${index}`),
          )}
        </LiquidGlass>;
        return;
    }
  }

  /** Three drops over an aurora, the last two about to meet. */
  private renderPicture(caption: string): void {
    const { palette } = this.viewModel;
    const drop = (left: `${number}%`, top: number, size: number, color: string): void => {
      <view position="absolute" left={left} top={top} width={size} height={size} borderRadius={size / 2} backgroundColor={color} />;
    };
    <view width="100%" marginBottom={14}>
      <OpticalView
        width="100%"
        height={PICTURE_HEIGHT}
        borderRadius={GLASS_METRICS.radius.card}
        slowClipping={true}
        backgroundColor="#1B2A7A"
        backgroundColorEnd="#7A2E9E"
        gradAngle={60}
        accessibilityLabel={caption}
      >
        {drop('-12%', 70, 220, '#2E6BF0')}
        {drop('48%', -90, 230, '#E0507F')}
        {drop('18%', 52, 74, '#5EEAD4')}
        {drop('43%', 40, 98, '#B8F7EA')}
        {drop('69%', 84, 46, '#5EEAD4')}
      </OpticalView>
      <label value={caption} font={systemFont(12)} color={palette.dimInk} marginTop={7} marginLeft={6} />
    </view>;
  }

  private renderBlock(block: ChatBlock, last: boolean, entryIndex: number, key: string): void {
    const { palette, readKey } = this.viewModel;
    const { ink } = palette;
    const marginBottom = last ? 0 : 8;
    if (block.kind === 'text') {
      <label
        value={block.text}
        font={TEXT_FONT}
        lineHeight={LINE_HEIGHT}
        numberOfLines={0}
        color={ink}
        marginLeft={4}
        marginRight={4}
        marginBottom={last ? 4 : 12}
      />;
      return;
    }
    <ChatPassage
      key={key}
      passageKey={key}
      title={block.title}
      read={key === readKey}
      mark={palette.mark}
      marginBottom={marginBottom}
      pulls={this.viewModel.pulls}
      onLayout={frame => this.onBlockLayout(entryIndex, key, block.title, frame)}
    >
      <GlassPlatter flexGrow={1} flexShrink={1} flexBasis={0} borderRadius={GLASS_METRICS.radius.tile} padding={12} paddingTop={10} paddingBottom={11}>
        <label value={block.title} font={STRONG_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={ink} marginBottom={2} />
        <label value={block.text} font={TEXT_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={ink} />
      </GlassPlatter>
    </ChatPassage>;
  }
}
