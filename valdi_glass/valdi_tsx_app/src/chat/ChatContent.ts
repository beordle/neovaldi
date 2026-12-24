import { GlassIconName } from 'glass_kit/src/GlassIcon';

export type ChatBlock =
  | { kind: 'text'; text: string }
  | { kind: 'point'; title: string; text: string };

export type ChatEntry =
  | { kind: 'time'; text: string }
  | { kind: 'divider'; text: string }
  /** A painted landscape, for the glass to have colour behind it. */
  | { kind: 'picture'; caption: string }
  | { kind: 'card'; icon: GlassIconName; title: string; blocks: readonly ChatBlock[] }
  | { kind: 'sent'; text: string; /** The title of the passage it asks about. */ about?: string };

const TALK: readonly ChatEntry[] = [
  { kind: 'time', text: '星期一 8:01' },
  {
    kind: 'card',
    icon: 'layers',
    title: '本周的展馆',
    blocks: [
      { kind: 'text', text: '这周的主题是「会变形的界面框架」。三件展品已经搭好，先从最上面那件看起就好。' },
      { kind: 'point', title: '合并的底栏', text: '输入框和标签栏在滚动时并成一行，让出一整行的高度给正文；往回滚，再分成两行。' },
      { kind: 'point', title: '不变的边', text: '标签栏的左边和下边、输入框的右边从头到尾不动。眼睛跟着不动的边，才会觉得是同一件东西在变形，而不是两张图在切换。' },
      { kind: 'point', title: '随手可停', text: '弹簧从当前的位置和速度出发，所以动画走到一半反向滚动，它会顺势折返，不会跳。' },
    ],
  },
  { kind: 'time', text: '星期二 8:01' },
  {
    kind: 'card',
    icon: 'target',
    title: '什么时候该变形',
    blocks: [
      { kind: 'text', text: '判断只看一件事：正文朝哪个方向移动了多远。' },
      { kind: 'point', title: '翻看旧消息', text: '从走到过的最远处往回移动超过 20 点，底栏收成一行。手指的细小抖动攒不到这个距离，所以不会触发。' },
      { kind: 'point', title: '回到新消息', text: '朝新消息的方向移动同样的距离，或者已经到了最底部，底栏恢复成两行。' },
      { kind: 'point', title: '越界回弹不算', text: '拉过头再弹回来，位置先被限制在正文的范围之内，因此回弹不会被误认为是反向滚动。' },
      { kind: 'text', text: '点一下收起的圆形标签，也能直接展开。' },
    ],
  },
  { kind: 'divider', text: '新回复' },
  { kind: 'time', text: '昨天 8:01' },
  {
    kind: 'card',
    icon: 'search',
    title: '早上好，来看看玻璃',
    blocks: [
      { kind: 'text', text: '这一页没有一个网页元素：文字、玻璃和弹簧都由 NeoValdi 编译成的 Wasm 计算，再交给 WebGPU 画出来。' },
      { kind: 'point', title: '正文从玻璃下面穿过', text: '每一块玻璃都在实时折射它背后的文字。慢慢滚动，注意输入框的上边缘，字在那里被弯折、提亮。' },
      { kind: 'point', title: '边缘渐隐', text: '底栏后面的正文淡进页面的底色，所以玻璃上的字始终读得清，而你仍然知道下面还有内容。' },
      { kind: 'point', title: '慢放', text: '点左上角把动画放慢到五分之一，再点右上角来回切换，能看清每一条边是怎么走的。' },
    ],
  },
  { kind: 'time', text: '今天 8:01' },
  {
    kind: 'card',
    icon: 'bolt',
    title: '试一试',
    blocks: [
      { kind: 'point', title: '点输入框', text: '收成一行的底栏会让出整行，标签退到一旁；在手机上，输入框停在键盘上方。' },
      { kind: 'point', title: '发一条消息', text: '回车或点右侧的按钮发送，正文会滚到最新的一条。' },
      { kind: 'point', title: '换成深色', text: '底栏右侧的按钮切换明暗，同一套材质换一套颜色。' },
    ],
  },
];

const TASKS: readonly ChatEntry[] = [
  { kind: 'time', text: '进行中' },
  {
    kind: 'card',
    icon: 'checklist',
    title: '底栏的下一步',
    blocks: [
      { kind: 'point', title: '搬进组件库', text: '几何与滚动判断已经和界面分开，别的屏幕也用得上时，再把它们移进 glass_kit。' },
      { kind: 'point', title: '真机上的手感', text: '在 iOS 和 Android 上比较阈值与弹簧，二者目前按录屏量出。' },
      { kind: 'point', title: '更大的字号', text: '文字放大之后，合并的一行是否还放得下占位文字。' },
    ],
  },
  { kind: 'time', text: '已完成' },
  {
    kind: 'card',
    icon: 'check',
    title: '这一版做好的',
    blocks: [
      { kind: 'point', title: '三种形态', text: '两行、一行、编辑中，每个元素在每种形态里都有自己的位置。' },
      { kind: 'point', title: '滚动判断', text: '有回差、不怕抖动、不受回弹影响，并有规格覆盖。' },
      { kind: 'point', title: '新图标', text: '对话、清单、卡片、话筒和声波，与图标集里的其他图标同样粗细。' },
    ],
  },
];

const SAVED: readonly ChatEntry[] = [
  { kind: 'time', text: '收藏' },
  {
    kind: 'card',
    icon: 'cards',
    title: '关于变形的几句话',
    blocks: [
      { kind: 'point', title: '一件东西，两种样子', text: '标签栏收起时不是消失，而是只剩下你正在看的那一个标签。' },
      { kind: 'point', title: '先换字，再移动', text: '占位文字在动画开始时就换成短的，于是移动过程中没有文字被截断。' },
      { kind: 'point', title: '次要的先走', text: '没有选中的标签和旁边的按钮边移动边淡出，把注意力留给留下来的两件。' },
      { kind: 'point', title: '跟着走的', text: '回到底部的按钮始终停在底栏上方同样的距离。底栏矮下去，它也跟着下来。' },
    ],
  },
  {
    kind: 'card',
    icon: 'heart',
    title: '弹簧而不是时长',
    blocks: [
      { kind: 'text', text: '弹簧没有固定的时长，只有刚度和阻尼。中途改变目标时，它带着已有的速度转向，这正是手指来回滚动时需要的。' },
      { kind: 'text', text: '展开用的弹簧略微松一些，落定时有一点余韵；收起用的更紧，干脆地让开。' },
    ],
  },
];

export interface ChatTab {
  label: string;
  icon: GlassIconName;
  /** Whether the chosen tab's icon is filled in, which suits an outline that closes. */
  fills: boolean;
  entries: readonly ChatEntry[];
}

export const CHAT_TABS: readonly ChatTab[] = [
  { label: '对话', icon: 'chat', fills: true, entries: TALK },
  { label: '任务', icon: 'checklist', fills: false, entries: TASKS },
  { label: '收藏', icon: 'cards', fills: false, entries: SAVED },
];

/** What the demo answers, saying that it is one. */
export function demoReply(about?: string): ChatEntry {
  const subject = about === undefined ? '' : `你问的是「${about}」，这个上下文是跟着消息一起发出的。`;
  return {
    kind: 'card',
    icon: 'smile',
    title: '收到',
    blocks: [{ kind: 'text', text: `${subject}这是演示里写好的回复，没有连接任何模型。` }],
  };
}
