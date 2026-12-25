import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { StatefulComponent } from 'valdi_core/src/Component';
import { LightVelaGlassRoot } from '../LightVelaGlassRoot';
import { CONVERSATIONS, Message, REPLIES, WORKBENCH_SNAPSHOT } from './WorkbenchContent';

export interface WorkbenchScreenViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardInset?: number;
  editingFieldBottom?: number;
}

interface WorkbenchScreenState {
  tab: string;
  dark: boolean;
  /** The conversation that is open, or null for one that has just been begun. */
  chatId: string | null;
  /** What has been said in each conversation; a new one is under NEW_CHAT until another is begun. */
  said: Readonly<Record<string, readonly Message[]>>;
  /** The conversation a reply is being written in. */
  replyingIn?: string;
}

/** The commands of LightVelaGlassRoot that this host answers. */
interface Command {
  type: string;
  tab?: string;
  chatId?: string | null;
  text?: string;
}

const NEW_CHAT = 'new';
const REPLY_AFTER_MS = 900;

/**
 * Stands in for the app that hosts LightVelaGlassRoot, so that it can be seen here: gives it a
 * snapshot made of sample content and answers its commands. Its settings button has no page to
 * open here, and changes between light and dark instead.
 *
 * @Component
 */
export class WorkbenchScreen extends StatefulComponent<WorkbenchScreenViewModel, WorkbenchScreenState> {
  state: WorkbenchScreenState = { tab: 'chat', dark: false, chatId: null, said: CONVERSATIONS };

  private readonly replying = new GlassTask(this);

  private onEvent = (type: string, value: string): void => {
    if (type === 'command') {
      this.answer(JSON.parse(value) as Command);
    }
  };

  private answer(command: Command): void {
    switch (command.type) {
      case 'selectTab':
        this.setState({ tab: command.tab ?? 'chat' });
        return;
      case 'selectSession':
        this.setState({ chatId: command.chatId ?? null });
        return;
      case 'newConversation':
        this.setState({ chatId: null, said: { ...this.state.said, [NEW_CHAT]: [] } });
        return;
      case 'sendMessage':
        this.send(command.text ?? '');
        return;
      case 'openLeaf':
        this.setState({ dark: !this.state.dark });
        return;
    }
  }

  private send(text: string): void {
    const chat = this.state.chatId ?? NEW_CHAT;
    this.say(chat, { role: 'user', text });
    this.setState({ replyingIn: chat });
    this.replying.after(REPLY_AFTER_MS, () => {
      this.say(chat, { role: 'assistant', text: REPLIES[(this.state.said[chat]?.length ?? 0) % REPLIES.length] });
      this.setState({ replyingIn: undefined });
    });
  }

  private say(chat: string, message: Message): void {
    this.setState({ said: { ...this.state.said, [chat]: [...(this.state.said[chat] ?? []), message] } });
  }

  onRender(): void {
    const { tab, dark, chatId, said, replyingIn } = this.state;
    const chat = chatId ?? NEW_CHAT;
    const rootJson = JSON.stringify({
      chatPlaceholder: '输入消息',
      snapshot: {
        ...WORKBENCH_SNAPSHOT,
        activeTab: tab,
        isDark: dark,
        activeChatId: chatId,
        activeChatTitle: WORKBENCH_SNAPSHOT.inboxEntries.find(entry => entry.chatId === chatId)?.title,
        isStreaming: replyingIn === chat,
        chatItems: (said[chat] ?? []).map((message, index) => ({ id: `${chat}-${index}`, ...message })),
      },
    });
    <LightVelaGlassRoot {...this.viewModel} rootJson={rootJson} onEvent={this.onEvent} />;
  }
}
