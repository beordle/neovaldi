/** How much the agent may do without asking. */
export type Access = 'read' | 'ask' | 'free';

export type RunStep =
  /** It works, and goes on by itself. */
  | { kind: 'work'; text: string }
  /** It waits for the person: to allow something, and for a danger with more than a tap. */
  | { kind: 'ask'; text: string; danger: boolean }
  /** It has changed files, which the person takes or leaves. */
  | { kind: 'changes'; files: number; added: number };

const work = (text: string): RunStep => ({ kind: 'work', text });

/**
 * What the pretended agent does with a task. What it asks depends on the access it was given:
 * reading asks nothing and changes nothing, and a danger is asked about however free it is.
 */
export function planRun(access: Access): readonly RunStep[] {
  if (access === 'read') {
    return [work('在读代码…'), work('在写结论…')];
  }
  return [
    work('在读代码…'),
    ...(access === 'ask' ? [{ kind: 'ask', text: '运行 npm test？', danger: false } as const] : []),
    work('在跑测试…'),
    { kind: 'ask', text: '删除 14 个旧文件？', danger: true },
    work('在整理改动…'),
    { kind: 'changes', files: 9, added: 128 },
  ];
}
