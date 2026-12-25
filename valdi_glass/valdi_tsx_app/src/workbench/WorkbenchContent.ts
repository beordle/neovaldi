/** Sample content for WorkbenchScreen, in the shape LightVelaGlassRoot reads a snapshot in. */

export interface Message {
  role: 'user' | 'assistant';
  text: string;
}

export const WORKBENCH_SNAPSHOT = {
  activeBotName: 'LightVela',
  aiGeneratedLabel: '内容由 AI 生成',
  inboxEntries: [
    { chatId: 'glass', title: '玻璃的折射', preview: '边缘弯得最厉害，中间几乎不动。', timeText: '09:41' },
    { chatId: 'trip', title: '周末去哪儿', preview: '两天的话，山里比海边合适。', timeText: '昨天' },
    { chatId: 'words', title: '改一段文案', preview: '第二版更短，先说结果。', timeText: '周三' },
    { chatId: 'plan', title: '下周的计划', preview: '把评审放在周二上午。', timeText: '周一' },
    { chatId: 'book', title: '读书笔记', preview: '第三章讲的是颜色如何被看见。', timeText: '12/18' },
    { chatId: 'cook', title: '冰箱里剩什么', preview: '番茄、鸡蛋、半颗洋葱，够做一碗面。', timeText: '12/16' },
    { chatId: 'photo', title: '挑一张照片', preview: '第二张，光从侧面来。', timeText: '12/12' },
  ],
  homeActivityGroups: [
    {
      id: 'today',
      title: '今天',
      rows: [
        { id: 'a', title: '整理了三段会议记录', detail: '09:20 · 已完成' },
        { id: 'b', title: '把周报草稿放进了创作空间', detail: '08:05 · 等你确认' },
      ],
    },
    { id: 'before', title: '昨天', rows: [{ id: 'c', title: '比较了两条周末路线', detail: '21:14 · 已完成' }] },
  ],
  creativeItems: [
    { id: 'weekly', title: '周报草稿', subtitle: '本周做完的、下周要做的，各三条' },
    { id: 'poster', title: '读书会海报', subtitle: '竖版，留白多一点' },
    { id: 'story', title: '睡前故事', subtitle: '一滴水从屋檐到海里' },
  ],
  automations: [
    { id: 'morning', name: '早间摘要', schedule: '每天 08:00', paused: false },
    { id: 'friday', name: '周五整理收件箱', schedule: '每周五 17:30', paused: false },
    { id: 'water', name: '提醒喝水', schedule: '每两小时', paused: true },
  ],
};

export const CONVERSATIONS: Readonly<Record<string, readonly Message[]>> = {
  glass: [
    { role: 'user', text: '为什么玻璃的边上看起来是弯的？' },
    {
      role: 'assistant',
      text: '因为边缘有一圈斜面。光穿过斜面时改变方向，后面的东西就像被推开了一点；中间是平的，光几乎直着过去，所以不变形。',
    },
    { role: 'user', text: '那为什么越靠边越明显？' },
    { role: 'assistant', text: '越靠边，斜面越陡，光偏得越多。边缘弯得最厉害，中间几乎不动。' },
  ],
  trip: [
    { role: 'user', text: '周末两天，去山里还是海边？' },
    { role: 'assistant', text: '两天的话，山里比海边合适：路上短，第二天中午走也不赶。' },
  ],
  words: [
    { role: 'user', text: '帮我把这段改短一点。' },
    { role: 'assistant', text: '第二版更短，先说结果，再说原因，客气话都去掉了。' },
  ],
  plan: [{ role: 'assistant', text: '把评审放在周二上午，周三留给修改。' }],
  book: [{ role: 'assistant', text: '第三章讲的是颜色如何被看见。' }],
  cook: [{ role: 'assistant', text: '番茄、鸡蛋、半颗洋葱，够做一碗面。' }],
  photo: [{ role: 'assistant', text: '第二张，光从侧面来，脸上有层次。' }],
};

export const REPLIES: readonly string[] = [
  '收到。这里是示例回复，用来看一问一答排在一起的样子。',
  '这一句短。',
  '这一句长一些，好看清几行文字铺在玻璃上时，行距和边距是不是合适，滚到页头下面时又会怎样。',
];
