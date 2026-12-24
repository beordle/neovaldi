import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { ChatTab } from './ChatContent';
import { ChatPalette } from './ChatPalette';
import { DOCK_MARGIN, DockForm, DockSpace, dockLayout, tabFrame } from './DockForm';

const BAR_PADDING = 5;
const TAB_ICON = 22;
const ACTION_SIZE = 36;
const JUMP_SIZE = 40;
const JUMP_GAP = 12;
const BADGE_SIZE = 18;
/** The colour an icon that is not filled in is filled with, so that the filling can fade. */
const NO_FILL = 'rgba(20,20,19,0)';

export interface ChatDockViewModel {
  form: DockForm;
  space: DockSpace;
  palette: ChatPalette;
  tabs: readonly ChatTab[];
  selectedTab: number;
  dark: boolean;
  /** Whether the newest message is out of sight, which shows the button that goes to it. */
  awayFromEnd: boolean;
  /** How many replies have not been seen; none hides the count. */
  unseen: number;
  onSelectTab: (index: number) => void;
  /** The disc the merged bar has become was tapped. */
  onExpand: () => void;
  onToggleDark: () => void;
  onJumpToEnd: () => void;
  onEditingChange: (editing: boolean) => void;
  onSend: (text: string) => void;
}

interface ChatDockState {
  draft: string;
}

/**
 * The glass at the bottom of the chat screen: the composer, the tab bar with the button at its
 * end, and the button that goes to the newest message.
 *
 * It draws the `form` it is given and starts no animation of its own: the owner changes the form
 * inside one, and everything here, each element placed by `dockLayout` in every form, travels
 * with it. Nothing is added or removed on the way, so a change of mind halfway turns the same
 * elements back from where they are.
 */
export class ChatDock extends StatefulComponent<ChatDockViewModel, ChatDockState> {
  state: ChatDockState = { draft: '' };

  private readonly input = new ElementRef<TextFieldInteractive>();

  private onDraftChange = (event: EditTextEvent): void => this.setState({ draft: event.text });
  private onEditBegin = (): void => this.viewModel.onEditingChange(true);
  private onEditEnd = (): void => this.viewModel.onEditingChange(false);

  private onSend = (): void => {
    const text = this.state.draft.trim();
    if (text.length > 0) {
      this.setState({ draft: '' });
      this.viewModel.onSend(text);
    }
  };

  /** The composer's glass takes the taps beside its text too. */
  private onTapComposer = (): void => {
    this.input.setAttribute('focused', true);
  };

  onRender(): void {
    const { form, space } = this.viewModel;
    const { composer, bar, accessory, top } = dockLayout(form, space);
    this.renderComposer(composer);
    this.renderAccessory(accessory);
    // Over the composer, whose left end comes out from behind the disc.
    this.renderBar(bar);
    this.renderJump(top);
  }

  private renderComposer(frame: { left: number; bottom: number; width: number; height: number }): void {
    const { form, palette } = this.viewModel;
    const { draft } = this.state;
    const sending = draft.trim().length > 0;
    <LiquidGlass
      key="composer"
      {...GlassMaterials.chrome}
      position="absolute"
      {...frame}
      borderRadius={pillRadius(frame.height)}
      glassTint={palette.theme.chromeTint}
      flexDirection="row"
      alignItems="center"
      paddingLeft={16}
      paddingRight={8}
    >
      <GlassIcon name="plus" size={24} color={palette.ink} marginRight={10} />
      <textfield
        ref={this.input}
        value={draft}
        // The short text is there from the first frame of the merge, so none is cut off on the way.
        placeholder={form === 'merged' ? '消息' : '给 NeoValdi 发消息'}
        placeholderColor={palette.dimInk}
        tintColor={palette.theme.accent}
        color={palette.ink}
        font={systemFont(17)}
        height={frame.height}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        accessibilityLabel="消息"
        onChange={this.onDraftChange}
        onEditBegin={this.onEditBegin}
        onEditEnd={this.onEditEnd}
        onReturn={this.onSend}
      />
      <GlassIcon name="mic" size={23} color={palette.ink} marginLeft={8} marginRight={12} />
      <GlassPressable
        width={ACTION_SIZE}
        height={ACTION_SIZE}
        borderRadius={pillRadius(ACTION_SIZE)}
        {...touchArea(ACTION_SIZE, ACTION_SIZE)}
        backgroundColor={palette.action}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={sending ? '发送' : '开始输入'}
        onTap={sending ? this.onSend : this.onTapComposer}
      >
        <GlassIcon name={sending ? 'arrowUp' : 'waveform'} size={20} color={palette.onAction} />
      </GlassPressable>
    </LiquidGlass>;
  }

  private renderBar(frame: { left: number; bottom: number; width: number; height: number }): void {
    const { form, palette, tabs, selectedTab, onExpand } = this.viewModel;
    const stacked = form === 'stacked';
    const chosen = tabFrame(selectedTab, tabs.length, frame.width, BAR_PADDING, !stacked);
    <LiquidGlass
      key="bar"
      {...GlassMaterials.chrome}
      position="absolute"
      {...frame}
      borderRadius={pillRadius(frame.height)}
      glassTint={palette.theme.chromeTint}
      opacity={form === 'editing' ? 0 : 1}
      touchEnabled={form !== 'editing'}
    >
      <view
        position="absolute"
        left={chosen.left}
        top={stacked ? BAR_PADDING : 0}
        width={chosen.width}
        height={stacked ? frame.height - BAR_PADDING * 2 : frame.height}
        borderRadius={pillRadius(stacked ? frame.height - BAR_PADDING * 2 : frame.height)}
        backgroundColor={palette.chosen}
        opacity={stacked ? 1 : 0}
      />
      {tabs.forEach((tab, index) => {
        const selected = index === selectedTab;
        const place = tabFrame(index, tabs.length, frame.width, BAR_PADDING, selected && !stacked);
        <ChatDockTab
          key={`tab-${index}`}
          index={index}
          tab={tab}
          selected={selected}
          left={place.left}
          width={place.width}
          height={frame.height}
          // Of the merged bar only the chosen tab is left, and tapping it opens the bar.
          shown={selected || stacked}
          filled={selected && stacked && tab.fills}
          palette={palette}
          onSelect={stacked ? this.viewModel.onSelectTab : onExpand}
        />;
      })}
    </LiquidGlass>;
  }

  private renderAccessory(frame: { left: number; bottom: number; width: number; height: number }): void {
    const { form, palette, dark, onToggleDark } = this.viewModel;
    const stacked = form === 'stacked';
    <LiquidGlass
      key="accessory"
      {...GlassMaterials.chrome}
      position="absolute"
      {...frame}
      borderRadius={pillRadius(frame.height)}
      glassTint={palette.theme.chromeTint}
      justifyContent="center"
      alignItems="center"
      opacity={stacked ? 1 : 0}
      touchEnabled={stacked}
      accessibilityLabel={dark ? '切换到浅色' : '切换到深色'}
      onTap={onToggleDark}
    >
      <GlassIcon name={dark ? 'sun' : 'moon'} size={TAB_ICON} color={palette.ink} />
    </LiquidGlass>;
  }

  private renderJump(dockTop: number): void {
    const { palette, awayFromEnd, unseen, onJumpToEnd } = this.viewModel;
    <layout
      key="jump"
      position="absolute"
      right={DOCK_MARGIN}
      bottom={dockTop + JUMP_GAP}
      width={JUMP_SIZE}
      height={JUMP_SIZE}
    >
      <LiquidGlass
        {...GlassMaterials.chrome}
        width={JUMP_SIZE}
        height={JUMP_SIZE}
        borderRadius={pillRadius(JUMP_SIZE)}
        glassTint={palette.theme.chromeTint}
        justifyContent="center"
        alignItems="center"
        opacity={awayFromEnd ? 1 : 0}
        touchEnabled={awayFromEnd}
        {...touchArea(JUMP_SIZE, JUMP_SIZE)}
        accessibilityLabel="回到最新消息"
        onTap={onJumpToEnd}
      >
        <GlassIcon name="arrowDown" size={21} color={palette.ink} />
      </LiquidGlass>
      <view
        position="absolute"
        right={-4}
        top={-5}
        width={BADGE_SIZE}
        height={BADGE_SIZE}
        borderRadius={pillRadius(BADGE_SIZE)}
        backgroundColor={palette.mark}
        justifyContent="center"
        alignItems="center"
        touchEnabled={false}
        opacity={awayFromEnd && unseen > 0 ? 1 : 0}
      >
        <label value={`${Math.max(1, unseen)}`} font={systemBoldFont(11)} color={palette.onMark} />
      </view>
    </layout>;
  }
}

interface ChatDockTabViewModel {
  index: number;
  tab: ChatTab;
  selected: boolean;
  left: number;
  width: number;
  height: number;
  shown: boolean;
  filled: boolean;
  palette: ChatPalette;
  onSelect: (index: number) => void;
}

/** One tab of the bar, an icon alone. */
class ChatDockTab extends Component<ChatDockTabViewModel> {
  private onTap = (): void => this.viewModel.onSelect(this.viewModel.index);

  onRender(): void {
    const { tab, selected, left, width, height, shown, filled, palette } = this.viewModel;
    <GlassPressable
      position="absolute"
      left={left}
      top={0}
      width={width}
      height={height}
      borderRadius={pillRadius(height)}
      justifyContent="center"
      alignItems="center"
      opacity={shown ? 1 : 0}
      touchEnabled={shown}
      accessibilityCategory="radio"
      accessibilityLabel={tab.label}
      accessibilityStateSelected={selected}
      onTap={this.onTap}
    >
      <GlassIcon name={tab.icon} size={TAB_ICON} color={palette.ink} fillColor={filled ? palette.ink : NO_FILL} />
    </GlassPressable>;
  }
}
