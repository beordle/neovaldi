import { GlassIconName } from 'glass_kit/src/GlassIcon';

export type ChatBlock =
  | { kind: 'text'; text: string }
  | { kind: 'point'; title: string; text: string };

export type ChatEntry =
  /** What the entries after it have in common: a time, a state. */
  | { kind: 'time'; text: string }
  /** Drops over an aurora, for the glass to have colour and edges behind it. */
  | { kind: 'picture'; caption: string }
  /** A piece of work the agent reports on. `meta` is what it took. */
  | { kind: 'card'; icon: GlassIconName; title: string; meta?: string; blocks: readonly ChatBlock[] }
  | { kind: 'sent'; text: string; /** The title of the passage it asks about. */ about?: string };

const WORK: readonly ChatEntry[] = [
  { kind: 'time', text: '材质' },
  {
    kind: 'card',
    icon: 'layers',
    title: '玻璃是怎么画的',
    meta: 'NeoValdi · WebGPU',
    blocks: [
      { kind: 'text', text: '这一页没有网页元素。形状、文字和弹簧由 NeoValdi 计算，每块玻璃都在实时折射它背后的画面。' },
      { kind: 'point', title: '边缘会弯', text: '光在边缘拐弯，所以字从玻璃下面经过时会先弯一下，再被放大。' },
      { kind: 'point', title: '靠近就相连', text: '两块玻璃离得够近，中间会长出一段脖子。再近一些，就成了一块。' },
      { kind: 'point', title: '断开也算话', text: '拉远到脖子撑不住，它会自己断。连着和断开，本身就能说明一件事还在不在进行。' },
    ],
  },
  { kind: 'picture', caption: '三滴玻璃，正要并到一起' },
  { kind: 'time', text: '动作' },
  {
    kind: 'card',
    icon: 'bolt',
    title: '为什么用弹簧',
    meta: '没有固定时长',
    blocks: [
      { kind: 'point', title: '随时能反悔', text: '动到一半改主意，它带着现在的速度转向，不会跳回起点重来。' },
      { kind: 'point', title: '轻重有别', text: '展开松一点，收起紧一点。手感上，前者像是递给你，后者像是让开。' },
      { kind: 'point', title: '看清过程', text: '点上面的 1× 放慢四倍，能看见脖子怎么拉长、在哪里断开。' },
    ],
  },
  { kind: 'time', text: '试验' },
  {
    kind: 'card',
    icon: 'sparkle',
    title: '六种说法，一块玻璃',
    meta: '上面切换',
    blocks: [
      { kind: 'point', title: '同一个母体', text: '东西都从底下那块玻璃里出来，也都回到它里面去。' },
      { kind: 'point', title: '各说一件事', text: '吞下、滴落、喂食、分身、扯断、牵引，每种只用形状讲清一个意思。' },
    ],
  },
];

const GOING: readonly ChatEntry[] = [
  { kind: 'time', text: '正在做' },
  {
    kind: 'card',
    icon: 'refresh',
    title: '清理旧登录页',
    meta: '第 2 步，共 4 步',
    blocks: [
      { kind: 'point', title: '已经换好', text: '三处引用都指向了新页面。' },
      { kind: 'point', title: '接下来', text: '跑一遍测试，再请你决定删不删旧文件。' },
    ],
  },
  { kind: 'time', text: '排着队' },
  {
    kind: 'card',
    icon: 'list',
    title: '给导出加进度',
    meta: '等上一件做完',
    blocks: [{ kind: 'text', text: '文件大的时候，现在看不出它有没有在动。' }],
  },
];

const DONE: readonly ChatEntry[] = [
  { kind: 'time', text: '本周收下的' },
  {
    kind: 'card',
    icon: 'check',
    title: '登录只点一次',
    meta: '1 个文件 · 12 项测试',
    blocks: [{ kind: 'text', text: '先等会话建好，再发请求。慢网络下也试过。' }],
  },
  {
    kind: 'card',
    icon: 'star',
    title: '新的登录头图',
    meta: '2 张图',
    blocks: [{ kind: 'text', text: '深浅两种外观各一张，跟着系统切换。' }],
  },
];

export interface ChatTab {
  label: string;
  icon: GlassIconName;
  entries: readonly ChatEntry[];
}

export const CHAT_TABS: readonly ChatTab[] = [
  { label: '派活', icon: 'sparkle', entries: WORK },
  { label: '进行', icon: 'refresh', entries: GOING },
  { label: '成果', icon: 'star', entries: DONE },
];

/** What the demo answers, saying that it is one. */
export function demoReply(about?: string): ChatEntry {
  const subject = about === undefined ? '' : `你指的是「${about}」，它随这句话一起交了过来。`;
  return {
    kind: 'card',
    icon: 'check',
    title: '收到',
    meta: '演示',
    blocks: [{ kind: 'text', text: `${subject}这句是写好的，没有连接任何模型。` }],
  };
}
