import { CHAT_TABS, ChatEntry, ChatTab } from '../chat/ChatContent';

/** The talk the console opens on, made up for it. */
const CONSOLE_TALK: readonly ChatEntry[] = [
  { kind: 'time', text: '登录页' },
  { kind: 'sent', text: '登录有时要点两次，查查' },
  {
    kind: 'card',
    icon: 'search',
    title: '第一次点击丢了',
    meta: '读了 6 个文件 · 40 秒',
    blocks: [
      { kind: 'point', title: '原因', text: '点得比会话建立得早，请求没有去处，被悄悄丢掉。第二次点，会话已经在了。' },
      { kind: 'point', title: '改法', text: '先等会话，再发请求。只动一个文件，接口不变。' },
    ],
  },
  { kind: 'sent', text: '改吧，头图也换一张' },
  { kind: 'picture', caption: '登录页头图 · 已放好' },
  {
    kind: 'card',
    icon: 'check',
    title: '两件都好了',
    meta: '1 个文件 · 12 项测试全过',
    blocks: [
      { kind: 'point', title: '登录', text: '慢网络下点一次就进。' },
      { kind: 'point', title: '留了个尾巴', text: '旧登录页还有三处在用。要清掉的话，我先换引用，再删文件。' },
    ],
  },
  { kind: 'time', text: '上手' },
  {
    kind: 'card',
    icon: 'bolt',
    title: '都从底下这块玻璃里长出来',
    meta: '派活、拨权限、点头、收货',
    blocks: [
      { kind: 'point', title: '右边的播放钮', text: '派一件活试试。它做到要紧处会鼓起来问你，做完把改动递过来。' },
      { kind: 'point', title: '左边的箭头', text: '往上长出权限、力度、记忆和语音，用完沉回去。' },
      { kind: 'point', title: '往回翻一翻', text: '标签栏会被吸进输入框。上面的「吸入、垂滴、合流、珠串」是四种吸法。' },
    ],
  },
];

const ME: readonly ChatEntry[] = [
  { kind: 'time', text: '这台控制台' },
  {
    kind: 'card',
    icon: 'smile',
    title: '一切都是演示',
    meta: '没有连接智能体，也不录音',
    blocks: [{ kind: 'text', text: '在别的标签里，输入框缩成右下角一滴。点它，随时接着派活。' }],
  },
];

/** The first is the talk with the agent, which the composer belongs to. */
export const CONSOLE_TABS: readonly ChatTab[] = [
  { ...CHAT_TABS[0], entries: CONSOLE_TALK },
  ...CHAT_TABS.slice(1),
  { label: '我', icon: 'smile', entries: ME },
];
