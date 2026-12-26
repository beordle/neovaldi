import { StatefulComponent } from 'valdi_core/src/Component';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { SpillPlay } from './SpillPlay';
import { SERIES, VOLUMES } from './Stickers';

/** One pack after another to shake empty. */
export class ShakePlay extends StatefulComponent<LiquidDropsViewModel, { emptied: number }> {
  state = { emptied: 0 };

  private next = (): void => this.setState({ emptied: this.state.emptied + 1 });

  onRender(): void {
    const { emptied } = this.state;
    <SpillPlay
      key={`pack-${emptied}`}
      {...this.viewModel}
      series={SERIES[emptied % SERIES.length]}
      volume={emptied % VOLUMES}
      doneLabel="换一包"
      onDone={this.next}
    />;
  }
}
