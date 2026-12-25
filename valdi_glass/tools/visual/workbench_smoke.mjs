// node tools/visual/workbench_smoke.mjs <baseUrl> <outDir> [part...]
//
// Uses the workbench (`?screen=workbench`), which is LightVelaGlassRoot with sample content in place
// of the app that hosts it: goes through its tabs, and has a conversation in it. A picture is left in
// <outDir> at every step. Names of parts after <outDir> run those alone. Exits with 1 if any fails.
import { trySections } from './smoke_lib.mjs';

const [baseUrl, outDir, ...only] = process.argv.slice(2);
if (!baseUrl || !outDir) {
  console.error('usage: node tools/visual/workbench_smoke.mjs <baseUrl> <outDir> [part...]');
  process.exit(2);
}

const parts = {
  标签: async (s, step) => {
    await step('inbox', () => s.find('最近对话'));
    for (const [tab, title] of [['首页', '伙伴动态'], ['创作', '创作空间'], ['任务', '定时任务'], ['对话', '最近对话']]) {
      await s.tap(tab);
      await step(tab, () => s.find(title));
    }
  },
  对话: async (s, step) => {
    await s.tap(/玻璃的折射/);
    await step('open', () => s.find('内容由 AI 生成'));
    await s.tap('输入消息');
    await s.page.keyboard.type('hello');
    // The button comes into use beside a field whose text has just changed its size.
    await step('typed', () => s.waitFor(async () => !(await s.find('发送')).disabled, 5000, 200, 'the send button to come into use'));
    await s.tap('发送');
    await step('sent', () => s.find('hello'));
    await step('answered', () => s.waitFor(() => s.has(/示例回复|这一句/), 8000, 200, 'the reply'));
    await s.tap('设置与账号');
    await step('dark');
    await s.tap('返回对话列表');
    await step('back', () => s.find('最近对话'));
  },
};

await trySections('workbench_smoke', parts, { baseUrl, outDir, screen: 'workbench', only });
