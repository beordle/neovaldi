import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { rectAt } from '../liquid/LiquidGeometry';
import { PickPlayState } from '../play/PickPlay';
import { GlassShell } from '../wall/GlassShell';
import { Pose } from '../wall/WallGeometry';
import { SiteGlow } from './SiteGlow';
import { shellAround, siteAt } from './Sites';
import { PUT_BACK, SiteWallPlay } from './SiteWallPlay';

interface DriftState extends PickPlayState {
  /** How much of a round the rows have made. */
  round: number;
}

const WALL: Pose = { tiltX: 24, tiltY: -22 };
const ROWS = 5;
const SITE = shellAround(132);
const GAP = 14;
const PITCH = SITE.width + GAP;
/** A row is this many sites over and over; after a round it looks as it did. */
const ROUND = 4;
const IN_ROW = ROUND + 4;
const ROUND_SECONDS = 30;

/** A wall seen from the side whose rows drift past each other by themselves. */
export class DriftPlay extends SiteWallPlay<DriftState> {
  state: DriftState = { round: 0 };

  private readonly rounds = new GlassTask(this);
  private readonly touch = Array.from({ length: ROWS * ROUND }, (_, i) => (): void => this.pick(i));

  onCreate(): void {
    this.rounds.after(0, () => this.goRound());
  }
  private goRound(): void {
    const duration = ROUND_SECONDS * this.viewModel.slowness;
    this.put({ round: 0 });
    this.animate({ duration, curve: AnimationCurve.Linear }, () => this.setState({ round: 1 }));
    this.rounds.after(duration * 1000, () => this.goRound());
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { light, tint } = siteAt(3);
    <SiteGlow key="glow" light={light} tint={tint} />;
    this.renderThings(
      heldOf => {
        this.renderWall();
        // The wall goes on under the veil, so what is off it comes from the middle and not from its own place.
        this.touch.forEach((_, i) => this.renderOffWall(i, siteAt(i * 2), rectAt(stage.width / 2, this.middle, SITE.width, SITE.height), heldOf(i)));
      },
      { putBackLabel: PUT_BACK },
    );
  }

  private renderWall(): void {
    const { stage } = this.viewModel;
    const width = IN_ROW * PITCH;
    const height = ROWS * (SITE.height + GAP);
    <OpticalView
      key="wall"
      {...WALL}
      position="absolute"
      left={(stage.width - width) / 2}
      top={stage.top + (stage.height - stage.top - height) / 2}
      width={width}
      height={height}
      ignoreParentViewport
    >
      {Array.from({ length: ROWS }, (_, row) => row).forEach(row => {
        // Every other row goes the other way, from where the first ones end up.
        const gone = row % 2 === 0 ? this.state.round : 1 - this.state.round;
        <view
          key={`row-${row}`}
          position="absolute"
          left={0}
          top={row * (SITE.height + GAP)}
          width={width + ROUND * PITCH}
          height={SITE.height}
          translationX={(0.5 - gone) * ROUND * PITCH}
          ignoreParentViewport
        >
          {Array.from({ length: IN_ROW + ROUND }, (_, i) => i).forEach(i => {
            const index = row * ROUND + (i % ROUND);
            const site = siteAt(index * 2);
            <GlassShell
              key={`site-${i}`}
              rect={{ left: (i - ROUND / 2) * PITCH, top: 0, ...SITE }}
              accessibilityLabel={site.name}
              onTap={this.touch[index]}
              content={(w, h) => {
                <image src={site.picture} width={w} height={h} objectFit="cover" />;
              }}
            />;
          })}
        </view>;
      })}
    </OpticalView>;
  }
}
