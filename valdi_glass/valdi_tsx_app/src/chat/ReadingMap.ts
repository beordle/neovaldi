import { clamp } from 'glass_kit/src/GlassGeometry';

/** A titled part of the conversation. */
export interface Passage {
  key: string;
  title: string;
  /** Where it starts, from the top of the conversation. */
  y: number;
}

/** How far down the screen the eye is taken to be, as a share of its height. */
const EYE = 0.4;

/** Where the passages of a conversation are, and so which one is being read. */
export class ReadingMap {
  private readonly passages = new Map<string, Passage>();
  private ordered: readonly Passage[] | undefined;

  place(passage: Passage): void {
    this.passages.set(passage.key, passage);
    this.ordered = undefined;
  }

  clear(): void {
    this.passages.clear();
    this.ordered = undefined;
  }

  /** From the oldest to the newest. */
  get all(): readonly Passage[] {
    this.ordered = this.ordered ?? Array.from(this.passages.values()).sort((a, b) => a.y - b.y);
    return this.ordered;
  }

  /** The passage under the eye with the conversation scrolled to `offset` in a view `height` high. */
  readAt(offset: number, height: number): Passage | undefined {
    const eye = offset + height * EYE;
    let read: Passage | undefined;
    for (const passage of this.all) {
      if (read !== undefined && passage.y > eye) {
        break;
      }
      read = passage;
    }
    return read;
  }

  /** How far along the scrolling, 0 to 1, each passage comes under the eye. */
  marks(maxOffset: number, height: number): number[] {
    return maxOffset <= 0 ? [] : this.all.map(passage => clamp((passage.y - height * EYE) / maxOffset, 0, 1));
  }
}
