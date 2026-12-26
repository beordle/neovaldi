import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { PackPlay } from './PackPlay';
import { PACKS } from './Packs';

const BUTTON_ROOM = 58;

/** Five packs of cards, each opened its own way: the effect packages card_pack, holo_card and light_burst. */
export class PacksScreen extends PlayStage {
  protected readonly title = '拆卡包';
  protected readonly tabs = PACKS.map(({ tab, hint }) => ({ label: tab, hint }));

  protected renderPlay(play: number, { stage, slowness }: LiquidDropsViewModel): void {
    const top = stage.top + 10;
    const outset = stage.outset ?? 0;
    // A dark table, whatever the wallpaper: foil and light are nothing on a bright one.
    <view key="table" position="absolute" left={-outset} top={top} width={stage.width + outset * 2} height={stage.height - top + 40} borderRadius={28} backgroundColor="#0d0b1f" touchEnabled={false} />;
    <PackPlay
      key={`pack-${play}`}
      pack={PACKS[play]}
      area={{ left: 0, top: top + 8, width: stage.width, height: stage.height - stage.bottomInset - top - 8 - BUTTON_ROOM }}
      slowness={slowness}
    />;
  }
}
