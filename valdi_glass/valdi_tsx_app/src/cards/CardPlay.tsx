import { GlassHeld } from 'glass_kit/src/GlassPickUpOrder';
import { PickPlay, PickPlayState } from '../play/PickPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { FLAT, Pose } from '../wall/WallGeometry';
import { CardPlace, middleOf } from './CardGeometry';
import { Card, CARD } from './Cards';
import { FoilCard } from './FoilCard';

export const PUT_BACK = '点一下放回去';

/** A card in its place, there to be taken up. */
export interface CardInPlace {
  place: CardPlace;
  pose?: Pose;
  lift?: number;
  zIndex?: number;
  /** Left out, it is taken up by some other way than a tap. */
  onTap?: () => void;
}

/** Cards on a dark table, any of which can be taken up for a closer look. */
export abstract class CardPlay<State extends PickPlayState> extends PickPlay<State> {
  /** The dark room the cards are in, lit by one of them. */
  protected renderTable(card: Card): void {
    <SiteGlow key="glow" light={card.light} tint={card.metal[1]} />;
  }

  /** One card, in its place or up close. */
  protected renderCardAt(key: string, card: Card, held: GlassHeld, { place, pose = FLAT, lift = 0, zIndex, onTap }: CardInPlace): void {
    const { stage } = this.viewModel;
    <FoilCard
      key={key}
      card={card}
      place={held.up ? { ...middleOf(stage), scale: closeUp(stage), rotation: 0 } : place}
      pose={held.turn ?? (held.up ? FLAT : pose)}
      lift={held.up ? 1 : lift}
      zIndex={held.zIndex ?? zIndex}
      accessibilityLabel={held.raised || onTap === undefined ? undefined : `${card.name}，${card.finish}`}
      onTap={onTap}
    />;
  }
}

/** How large a card is up close: as large as leaves room to tilt it. */
export const closeUp = (stage: { width: number; height: number; top: number }): number =>
  Math.min((stage.width - 76) / CARD.width, (stage.height - stage.top - 90) / CARD.height, 1.5);
