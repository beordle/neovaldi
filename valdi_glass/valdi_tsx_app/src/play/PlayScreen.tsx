import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { BloomPlay } from './BloomPlay';
import { EdgePlay } from './EdgePlay';
import { IslandPlay } from './IslandPlay';
import { LensPlay } from './LensPlay';
import { PlayStage, PlayTab } from './PlayStage';
import { PullPlay } from './PullPlay';
import { TwinPlay } from './TwinPlay';

const PLAYS: readonly PlayTab[] = [
  { label: '贴边', hint: '把右边那颗球拽出来，扔到另一边；点一下分出三滴' },
  { label: '绽放', hint: '按住任意一处不放，滑向一瓣，松手' },
  { label: '看穿', hint: '绿字是译文，黄字是解释；拖动镜片，靠近会融在一起' },
  { label: '下拉', hint: '按住页面往下拉，扯断那一滴再松手' },
  { label: '小岛', hint: '点底下的按钮多做一件事；点岛，点岛边的水滴' },
  { label: '分合', hint: '把回答往下扯成两份，再推回去' },
];

/**
 * Six ways to handle liquid glass, away from any composer: each has one gesture and its own page.
 *
 * @Component
 */
export class PlayScreen extends PlayStage {
  protected readonly title = '六种手感';
  protected readonly tabs = PLAYS;

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <EdgePlay key="edge" {...viewModel} />;
        return;
      case 1:
        <BloomPlay key="bloom" {...viewModel} />;
        return;
      case 2:
        <LensPlay key="lens" {...viewModel} />;
        return;
      case 3:
        <PullPlay key="pull" {...viewModel} />;
        return;
      case 4:
        <IslandPlay key="island" {...viewModel} />;
        return;
      default:
        <TwinPlay key="twin" {...viewModel} />;
    }
  }
}
