import { GlassPickUp, GlassPickUpViewModel } from 'glass_kit/src/GlassPickUp';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidPlay } from './LiquidPlay';

export interface PickPlayState {
  /** Which of the things is up close. */
  picked?: number;
}

/** A page of things of which one can be taken up for a closer look: the kit's `GlassPickUp`, at the pace of the page. */
export abstract class PickPlay<State extends PickPlayState> extends LiquidPlay<State> {
  protected pick(picked: number): void {
    const change: PickPlayState = { picked };
    this.put(change as Partial<State>);
  }
  protected putBack = (): void => {
    const change: PickPlayState = { picked: undefined };
    this.put(change as Partial<State>);
  };

  protected renderThings(render: GlassPickUpViewModel['render'], look: Omit<GlassPickUpViewModel, 'picked' | 'onPutBack' | 'render'>): void {
    <GlassPickUp
      key="things"
      picked={this.state.picked}
      onPutBack={this.putBack}
      opens={this.paced(GlassMotion.open)}
      closes={this.paced(GlassMotion.dismiss)}
      {...look}
      render={render}
    />;
  }

  protected renderGlass(): void {}
}
