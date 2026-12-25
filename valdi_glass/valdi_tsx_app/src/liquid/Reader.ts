/** Whether what was added holds something the reader said. */
export function readerSpoke(before: readonly { kind: string }[], after: readonly { kind: string }[]): boolean {
  return after.slice(before.length).some(entry => entry.kind === 'sent');
}

/**
 * Whether going from `from` to `to` was the reader turning back. Taking them along only ever goes
 * towards the end, and a page that became shorter leaves them at it, so any other way back is
 * theirs, whether by a finger or by the wheel, which starts no drag.
 */
export function readerTurnedBack(from: number, to: number, maxOffset: number): boolean {
  return to < from && to < maxOffset;
}
