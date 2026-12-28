import { Ink } from 'glass_kit/src/GlassEffects.generated';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { LAMP_START, LampPlay, LampPlayState } from './LampPlay';
import { tileAt } from './MaterialGeometry';
import { MaterialPiece } from './MaterialPiece';
import { CARD, LOOKS, MATERIALS } from './Materials';

/** All of them on one table: move the lamp, and each answers in its own way. */
export class AllMaterialsPlay extends LampPlay<LampPlayState, LiquidDropsViewModel & { onOpen: (index: number) => void }> {
  state = LAMP_START;

  private readonly open = LOOKS.map((_, i) => (): void => this.viewModel.onOpen(i));

  protected renderThings(): void {
    const { stage } = this.viewModel;
    const { lamp } = this.state;
    LOOKS.forEach((look, i) => {
      const { scale, ...tile } = tileAt(i, LOOKS.length, CARD, stage, Math.max(8, stage.bottomInset));
      const { card, marked, radius, edge, stitched, mark, kind } = look.kind === 'ink' ? { ...MATERIALS.cotton, mark: undefined } : look;
      <view key={look.kind} position="absolute" {...tile} accessibilityLabel={`${look.name}，细看`} onTap={this.open[i]}>
        <MaterialPiece width={tile.width} height={tile.height} scale={scale} kind={kind} color={card} image={mark} marked={marked} radius={radius} edge={edge} stitched={stitched} lift={8} lamp={lamp} />
        {look.kind === 'ink' ? this.renderStrokes(scale) : undefined}
      </view>;
    });
  }

  private renderStrokes(scale: number): void {
    const { lamp } = this.state;
    const pen = { position: 'absolute', color: '#1B2350', wet: 1, lightX: lamp.x, lightY: lamp.y, touchEnabled: false } as const;
    <Ink key="tick" {...pen} left={36 * scale} top={26 * scale} width={96 * scale} height={104 * scale} stroke="tick" nib={13 * scale} />;
    <Ink key="ring" {...pen} left={140 * scale} top={36 * scale} width={112 * scale} height={88 * scale} stroke="ring" nib={7 * scale} />;
  }
}
