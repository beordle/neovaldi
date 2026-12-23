import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

export const MENU_CHOICES: string[] = ['空间音频', '自适应降噪', '通透模式', '关闭声场'];

export interface PullMenuSelection {
  /** One of `MENU_CHOICES`. */
  choice: string;
  /** The unread count the menu's two buttons change. The trigger card and the dock's list tab show a badge while it is above zero. */
  badgeCount: number;
}

const DEFAULT_SELECTION: PullMenuSelection = { choice: MENU_CHOICES[0], badgeCount: 3 };

/** What the pull-down menu has chosen and the unread badge it controls. */
export class PullMenuStore extends GlassStore<PullMenuSelection> {
  constructor() {
    super(DEFAULT_SELECTION);
  }

  choose(choice: string): void {
    if (choice !== this.current.choice) {
      this.set({ ...this.current, choice });
    }
  }

  addBadge(): void {
    this.set({ ...this.current, badgeCount: this.current.badgeCount + 1 });
  }

  clearBadge(): void {
    if (this.current.badgeCount !== 0) {
      this.set({ ...this.current, badgeCount: 0 });
    }
  }
}

export const PullMenuProvider = createProviderComponentWithKeyName<PullMenuStore>('GalleryPullMenu');

export class PullMenuSource extends StoreSource<PullMenuSelection, PullMenuStore> {
  constructor(owner: Component<any, any>) {
    super(owner, PullMenuProvider, DEFAULT_SELECTION);
  }
}
