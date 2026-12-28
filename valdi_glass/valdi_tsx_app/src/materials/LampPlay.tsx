import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { lampAt } from './MaterialGeometry';

export interface LampPlayState {
  /** Where the one lamp is that everything is lit by, -1 to 1 from its place. */
  lamp: Point;
}

/** It comes in from the side, so that every material shows at once what it does with light. */
export const LAMP_START: LampPlayState = { lamp: { x: 0.9, y: -0.5 } };
const HOME: Point = { x: -0.1, y: 0 };
const COMING = { stiffness: 16, damping: 8 };

/** Things on a table under one lamp, which goes where a finger on the table goes. */
export abstract class LampPlay<State extends LampPlayState, ViewModel extends LiquidDropsViewModel = LiquidDropsViewModel> extends LiquidPlay<State, ViewModel> {
  private readonly carry = new DragGesture(this, {
    // A finger that does not move is for the thing it is on.
    begins: 'move',
    onMove: finger => this.flow({ lamp: lampAt(finger, this.viewModel.stage) } as Partial<State>, GlassMotion.select),
    onEnd: () => {},
  });

  onCreate(): void {
    this.flow({ lamp: HOME } as Partial<State>, COMING);
  }

  protected abstract renderThings(): void;

  protected renderPage(): void {
    <view position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor={this.viewModel.palette.dark ? '#4A453F' : '#CFCAC3'} {...this.carry.handlers}>
      {this.renderThings()}
    </view>;
  }

  protected renderGlass(): void {}
}
