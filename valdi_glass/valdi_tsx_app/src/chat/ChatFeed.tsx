import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { GeometricPath, GeometricPathBuilder, GeometricPathScaleType } from 'valdi_core/src/GeometricPath';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ChatBlock, ChatEntry } from './ChatContent';
import { ChatPalette } from './ChatPalette';
import { Passage } from './ReadingMap';
import { ChatPassage, PassagePulls } from './ChatPassage';

const TEXT_FONT = systemFont(16);
const STRONG_FONT = systemBoldFont(16);
const LINE_HEIGHT = 1.22;

const PICTURE_HEIGHT = 170;

const WAVE_LENGTH = 11;
const WAVE_COUNT = 13;
const WAVE_HEIGHT = 6;

/** The wavy rule beside "new replies". */
function buildWave(): GeometricPath {
  const builder = new GeometricPathBuilder(WAVE_LENGTH * WAVE_COUNT, WAVE_HEIGHT, GeometricPathScaleType.Contain);
  const middle = WAVE_HEIGHT / 2;
  builder.moveTo(0, middle);
  for (let i = 0; i < WAVE_COUNT * 2; i++) {
    const x = (i * WAVE_LENGTH) / 2;
    builder.quadTo(x + WAVE_LENGTH / 4, i % 2 === 0 ? -1 : WAVE_HEIGHT + 1, x + WAVE_LENGTH / 2, middle);
  }
  return builder.build();
}

let wave: GeometricPath | undefined;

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
        <label value={entry.text} font={systemFont(12)} color={palette.dimInk} alignSelf="center" marginTop={14} marginBottom={22} />;
        return;
      case 'divider':
        <layout flexDirection="row" alignItems="center" justifyContent="center" marginTop={18} marginBottom={8}>
          {this.renderWave()}
          <label value={entry.text} font={systemBoldFont(12)} color={palette.mark} marginLeft={8} marginRight={8} />
          {this.renderWave()}
        </layout>;
        return;
      case 'sent':
        <view
          alignSelf="flex-end"
          maxWidth="80%"
          backgroundColor={palette.bubble}
          borderRadius={20}
          padding={12}
          paddingLeft={16}
          paddingRight={16}
          marginBottom={14}
        >
          {entry.about !== undefined ? (
            <label value={`关于「${entry.about}」`} font={systemFont(13)} color={palette.dimInk} marginBottom={4} />
          ) : undefined}
          <label value={entry.text} font={TEXT_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={palette.ink} />
        </view>;
        return;
      case 'picture':
        <view width="100%" marginBottom={14}>
          <OpticalView
            width="100%"
            height={PICTURE_HEIGHT}
            borderRadius={22}
            slowClipping={true}
            backgroundColor="#F3B27A"
            backgroundColorEnd="#D8604A"
            gradAngle={90}
            accessibilityLabel={entry.caption}
          >
            <view position="absolute" left="62%" top={34} width={50} height={50} borderRadius={25} backgroundColor="#FFE6B8" />
            <view position="absolute" left="-20%" top={88} width="85%" height={320} borderRadius={160} backgroundColor="#A8485A" />
            <view position="absolute" left="35%" top={106} width="95%" height={320} borderRadius={160} backgroundColor="#5D3560" />
          </OpticalView>
          <label value={entry.caption} font={systemFont(13)} color={palette.dimInk} marginTop={8} marginLeft={4} />
        </view>;
        return;
      case 'card':
        <view width="100%" backgroundColor={palette.card} borderRadius={22} padding={16} paddingTop={18} marginBottom={14}>
          <GlassIcon name={entry.icon} size={32} color={palette.ink} marginBottom={12} />
          <label value={entry.title} font={STRONG_FONT} color={palette.ink} marginBottom={8} />
          {entry.blocks.forEach((block, index) => 
            this.renderBlock(block, index === entry.blocks.length - 1, entryIndex, `${entryIndex}-${index}`),
          )}
        </view>;
        return;
    }
  }

  private renderBlock(block: ChatBlock, last: boolean, entryIndex: number, key: string): void {
    const { palette, readKey } = this.viewModel;
    const { ink } = palette;
    const marginBottom = last ? 0 : 12;
    if (block.kind === 'text') {
      <label value={block.text} font={TEXT_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={ink} marginBottom={marginBottom} />;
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
      <view width={6} height={6} borderRadius={3} backgroundColor={ink} marginLeft={9} marginRight={9} marginTop={7} />
      <layout flexGrow={1} flexShrink={1} flexBasis={0}>
        <label value={block.title} font={STRONG_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={ink} />
        <label value={block.text} font={TEXT_FONT} lineHeight={LINE_HEIGHT} numberOfLines={0} color={ink} />
      </layout>
    </ChatPassage>;
  }

  private renderWave(): void {
    wave = wave ?? buildWave();
    <shape
      path={wave}
      width={WAVE_LENGTH * WAVE_COUNT}
      height={WAVE_HEIGHT}
      flexShrink={1}
      strokeColor={this.viewModel.palette.markLine}
      strokeWidth={1.2}
      strokeCap="round"
    />;
  }
}
