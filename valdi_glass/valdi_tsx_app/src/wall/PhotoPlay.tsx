import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { LiquidPlay } from '../play/LiquidPlay';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { AcrylicSlab } from './AcrylicSlab';
import { WallBackdrop } from './WallBackdrop';
import { clinging, sizeAt } from './WallGeometry';

interface PhotoState {
  at: number;
  pull: number;
}

const PHOTOS = [0, 1, 2, 3, 2, 1, 0, 3].map((picture, i) => ({ picture, name: `${SAMPLE_PICTURES[picture].name} ${Math.floor(i / 4) + 1}` }));
const EDGES = ['#ff9a6a', '#6ac6e8', '#6fd09a', '#c3cbd8'];
/** A drag this long brings the next photo. */
const REACH = 120;
const TURN = 58;

/** A row of photos in acrylic: the middle one faces you, the rest stand turned to it, and a finger feels each one catch. */
export class PhotoPlay extends LiquidPlay<PhotoState> {
  state: PhotoState = { at: 1, pull: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.settle,
    onMove: ({ deltaX }) => this.put({ pull: -deltaX / REACH }),
    onEnd: ({ flickX }) => {
      const now = this.now;
      this.put({ at: now, pull: 0 });
      this.flow({ at: clamp(Math.round(now - (flickX * 1.4) / REACH), 0, PHOTOS.length - 1) });
    },
  });
  private get now(): number {
    return clamp(this.state.at + this.state.pull, -0.35, PHOTOS.length - 0.65);
  }
  private readonly bring = PHOTOS.map((_, i) => (): void => this.flow({ at: i }));

  protected renderPage(): void {
    const { stage, palette } = this.viewModel;
    const at = clinging(this.now);
    const width = Math.min(236, stage.width * 0.6);
    const height = width * 1.28;
    const top = stage.top + (stage.height - stage.top - height) / 2 - 24;
    <view position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <WallBackdrop key="backdrop" width={stage.width} height={stage.height} />
      {PHOTOS.forEach(({ picture, name }, i) => {
        const off = i - at;
        const turned = clamp(off, -1, 1);
        <AcrylicSlab
          key={`photo-${i}`}
          zIndex={50 - Math.round(Math.abs(off) * 4)}
          rect={{ left: (stage.width - width) / 2 + turned * width * 0.52 + (off - turned) * 52, top, width, height }}
          pose={{ tiltX: 0, tiltY: -TURN * turned }}
          scale={sizeAt(Math.abs(turned) * 190)}
          thickness={16}
          borderRadius={20}
          glow={EDGES[picture]}
          accessibilityLabel={name}
          onTap={this.bring[i]}
          print={(w, h) => {
            <image src={SAMPLE_PICTURES[picture].url} width={w} height={h} objectFit="cover" />;
          }}
        />;
      })}
      <label key="name" position="absolute" left={0} top={top + height + 34} width="100%" textAlign="center" value={PHOTOS[clamp(Math.round(at), 0, PHOTOS.length - 1)].name} font={systemBoldFont(18)} color={palette.ink} />
    </view>;
  }

  protected renderGlass(): void {}
}
