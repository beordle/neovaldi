import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { AllMaterialsPlay } from './AllMaterialsPlay';
import { OneMaterialPlay } from './OneMaterialPlay';
import { TogetherPlay } from './TogetherPlay';

const CLOSE_TO = 1;

/** Real materials under one lamp: all of them, one close to, and a page of an app made of them. */
export class MaterialsScreen extends PlayStage {
  protected readonly title = '材质';
  protected readonly tabs = [
    { label: '全部', hint: '手指在空处拖动，灯就跟着走；点一块细看' },
    { label: '细看', hint: '按住卡片，每种材质的反应都不同' },
    { label: '混搭', hint: '各做各擅长的事，同一盏灯照着' },
  ];

  /** The one that was tapped, which the page for one starts with. */
  private opened = 0;
  private onOpen = (opened: number): void => {
    this.opened = opened;
    this.onPlay(CLOSE_TO);
  };

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <AllMaterialsPlay key="all" {...viewModel} onOpen={this.onOpen} />;
        return;
      case CLOSE_TO:
        <OneMaterialPlay key="one" {...viewModel} first={this.opened} />;
        return;
      default:
        <TogetherPlay key="together" {...viewModel} />;
    }
  }
}
