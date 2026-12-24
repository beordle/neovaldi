import { ChatEntry } from '../chat/ChatContent';

/** The talk the console opens on, made up for it. */
export const CONSOLE_TALK: readonly ChatEntry[] = [
  { kind: 'time', text: '昨天 17:20' },
  { kind: 'sent', text: '登录偶尔要点两次，帮我查一下' },
  {
    kind: 'card',
    icon: 'search',
    title: '找到原因了',
    blocks: [
      { kind: 'text', text: '第一次点击时，会话还没有建好，请求被悄悄丢掉。第二次点击，会话已经在了，所以能进。' },
      { kind: 'point', title: '为什么是偶尔', text: '网络快的时候，会话在你点击之前就建好了，所以平时看不出来。' },
      { kind: 'point', title: '怎么改', text: '先等会话建好，再把请求发出去。改动集中在一个文件里，没有动接口。' },
    ],
  },
  { kind: 'sent', text: '改吧，顺便把登录页的头图换掉' },
  { kind: 'picture', caption: '新的头图，已经放进登录页' },
  {
    kind: 'card',
    icon: 'check',
    title: '都改好了',
    blocks: [
      { kind: 'point', title: '登录', text: '在慢网络下试过，点一次就能进。12 项测试全部通过。' },
      { kind: 'point', title: '还剩一件事', text: '旧的登录页还有三处在引用。要清掉的话，我先把它们换到新页面，再删文件，中途不会断。' },
    ],
  },
  { kind: 'divider', text: '新回复' },
  { kind: 'time', text: '今天 8:01' },
  { kind: 'picture', caption: '深色模式用的头图' },
  {
    kind: 'card',
    icon: 'bolt',
    title: '试一试下面这条控制台',
    blocks: [
      { kind: 'point', title: '点加号', text: '权限、力度、上下文和语音，都从输入框里长出来，用完缩回去。' },
      { kind: 'point', title: '点右边的黑色按钮', text: '派一个活给它。它会先干活，再鼓出来问你，最后把改动交给你收下。' },
      { kind: 'point', title: '四种表面', text: '顶部中间切换，只换表面，形状不变。混搭是要读的用磨砂，要按的用清玻璃。' },
    ],
  },
];

export const MINE: readonly ChatEntry[] = [
  { kind: 'time', text: '我的' },
  {
    kind: 'card',
    icon: 'smile',
    title: '这一页是演示',
    blocks: [{ kind: 'text', text: '标签栏展开时，输入框缩成右边一颗；点它，随时回到对话里说话。' }],
  },
];
