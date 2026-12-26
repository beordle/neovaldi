import { LiquidPlay } from '../play/LiquidPlay';
import { Held } from '../wall/Held';
import { SiteGlow } from '../sites/SiteGlow';
import { CardPlace } from './CardGeometry';
import { Card, CARD } from './Cards';
import { FoilCard } from './FoilCard';

export interface CardPlayState {
  /** The card that is held up close, and the place it left. */
  taken?: { card: Card; from: CardPlace };
}

/** Cards on a dark table, any of which can be taken up for a closer look. */
export abstract class CardPlay<State extends CardPlayState> extends LiquidPlay<State> {
  protected take(card: Card, from: CardPlace): void {
    const change: CardPlayState = { taken: { card, from } };
    this.put(change as Partial<State>);
  }
  private onPutBack = (): void => {
    const change: CardPlayState = { taken: undefined };
    this.put(change as Partial<State>);
  };

  /** The dark room the cards are in, lit by one of them. */
  protected renderTable(card: Card): void {
    <SiteGlow key="glow" light={card.light} tint={card.metal[1]} />;
  }

  protected renderGlass(): void {
    const { taken } = this.state;
    if (taken === undefined) {
      return;
    }
    const { card, from } = taken;
    const { stage } = this.viewModel;
    <Held
      key="held"
      {...this.viewModel}
      accessibilityLabel={`${card.name}，点一下放回去`}
      onPutBack={this.onPutBack}
      render={({ up, middle, tiltX, tiltY }) => {
        const near: CardPlace = { ...middle, scale: closeUp(stage), rotation: 0 };
        <FoilCard key="card" card={card} place={up === 1 ? near : from} pose={{ tiltX, tiltY }} lift={up} />;
      }}
    />;
  }
}

/** How large a card is up close: as large as leaves room to tilt it. */
export const closeUp = (stage: { width: number; height: number; top: number }): number =>
  Math.min((stage.width - 76) / CARD.width, (stage.height - stage.top - 90) / CARD.height, 1.5);
