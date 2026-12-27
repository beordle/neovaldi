import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassHeld } from 'glass_kit/src/GlassPickUpOrder';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { centreOf, MARGIN, Point, Rect } from '../liquid/LiquidGeometry';
import { PickPlay, PickPlayState } from '../play/PickPlay';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { drawnTo, FLAT } from './WallGeometry';

interface RecordState extends PickPlayState {
  finger?: Point;
  /** Turns the record has made. */
  turns: number;
}

const RECORDS = ['晚风', '灯塔', '第七街', '雨后', '远山', '慢船', '白噪音', '旧胶片', '凌晨四点', '小城', '候鸟', '回声'];
const INKS = ['#f0745a', '#3aa6c9', '#7a62e8', '#2f9e78', '#e0a03a', '#c94f86'];
const COLUMNS = 3;
const GAP = 12;
const REACH = 92;
/** A finger that has gone no further than this has tapped. */
const TAP = 10;
const OPEN_SIZE = 196;
const TURN_SECONDS = 3.2;
const FOLLOW = { stiffness: 700, damping: 48 };

/** Covers that a finger draws like a magnet: the near ones rise and lean to it. One tapped comes out and plays. */
export class RecordPlay extends PickPlay<RecordState> {
  state: RecordState = { turns: 0 };

  private readonly turning = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: ({ x, y }) => this.follow(x, y),
    onMove: ({ x, y }) => this.follow(x, y),
    onEnd: ({ x, y, deltaX, deltaY }) => {
      const tapped = Math.hypot(deltaX, deltaY) < TAP ? this.covers().findIndex(cover => holds(cover, x, y)) : -1;
      this.flow({ finger: undefined }, GlassMotion.bouncy);
      if (tapped >= 0) {
        this.pick(tapped);
        this.turn();
      }
    },
  });
  private follow(x: number, y: number): void {
    this.flow({ finger: { x, y } }, { ...GlassMotion.settle, ...FOLLOW });
  }
  protected putBack = (): void => {
    this.turning.cancel();
    this.put({ picked: undefined });
  };
  /** One turn after another while a record is out. */
  private turn(): void {
    this.animate({ duration: TURN_SECONDS, curve: AnimationCurve.Linear, beginFromCurrentState: true }, () =>
      this.setState({ turns: this.state.turns + 1 }),
    );
    this.turning.after(TURN_SECONDS * 1000, () => this.turn());
  }

  private get size(): number {
    return (this.viewModel.stage.width - MARGIN * 2 - GAP * (COLUMNS - 1)) / COLUMNS;
  }
  private covers(): Rect[] {
    const { size } = this;
    const top = this.viewModel.stage.top + 22;
    return RECORDS.map((_, i) => ({
      left: MARGIN + (i % COLUMNS) * (size + GAP),
      top: top + Math.floor(i / COLUMNS) * (size + GAP + 4),
      width: size,
      height: size,
    }));
  }

  /** The middle of the cover that is out: there is room for its record beside it. */
  private get middle(): Point {
    const { stage } = this.viewModel;
    return { x: stage.width / 2 - 34, y: stage.top + (stage.height - stage.top) / 2 - 20 };
  }

  protected renderPage(): void {
    const covers = this.covers();
    this.renderThings(
      heldOf =>
        covers.forEach((cover, i) => {
          const held = heldOf(i);
          if (held.raised) {
            this.renderRecord(i, held);
          }
          this.renderCover(i, cover, held);
        }),
      { handlers: this.drag.handlers, accessibilityLabel: '唱片墙', putBackLabel: '放回去', mostTurn: 0 },
    );
  }

  /** The record of cover `i`, which slides out of its right side once it is up, and its name under it. */
  private renderRecord(i: number, { up, zIndex }: GlassHeld): void {
    const { middle } = this;
    const disc = OPEN_SIZE * 0.94;
    <view key={`slot-${i}`} position="absolute" left={middle.x + OPEN_SIZE / 2} top={middle.y - disc / 2} width={disc / 2} height={disc} zIndex={zIndex} opacity={up ? 1 : 0} slowClipping touchEnabled={false}>
      <view position="absolute" left={-disc / 2 + 4} top={0} width={disc} height={disc} translationX={up ? 0 : -disc / 2} rotation={this.state.turns * Math.PI * 2}>
        {this.renderDisc(disc, INKS[i % INKS.length])}
      </view>
    </view>;
    <label key={`name-${i}`} position="absolute" left={0} top={middle.y + OPEN_SIZE / 2 + 18} width="100%" zIndex={zIndex} opacity={up ? 1 : 0} textAlign="center" value={`正在播放 · ${RECORDS[i]}`} font={systemBoldFont(18)} color="#ffffff" />;
  }

  private renderCover(i: number, cover: Rect, held: GlassHeld): void {
    const { finger } = this.state;
    const { middle } = this;
    const at = centreOf(cover);
    const drawn = finger === undefined ? { ...FLAT, dx: 0, dy: 0, scale: 1 } : drawnTo(finger, at, REACH);
    const pose = held.up ? { ...FLAT, dx: middle.x - at.x, dy: middle.y - at.y, scale: OPEN_SIZE / cover.width } : drawn;
    const zIndex = held.zIndex ?? Math.round(drawn.scale * 50) - 50;
    const ink = INKS[i % INKS.length];
    <view key={`cover-${i}`} position="absolute" {...cover} zIndex={zIndex} translationX={pose.dx} translationY={pose.dy} scaleX={pose.scale} scaleY={pose.scale} touchEnabled={false}>
      <OpticalView
        tiltX={pose.tiltX}
        tiltY={pose.tiltY}
        width={cover.width}
        height={cover.height}
        borderRadius={12}
        backgroundColor={ink}
        backgroundColorEnd={INKS[(i + 2) % INKS.length]}
        gradAngle={i * 47}
        clipToBounds
        hasShadow
        shadowBlur={16}
        shadowOffsetY={8}
        shadowColor="rgba(0, 0, 0, 0.35)"
      >
        {i % 3 === 1 ? (
          <image key="picture" position="absolute" left={0} top={0} width="100%" height="100%" src={SAMPLE_PICTURES[i % SAMPLE_PICTURES.length].url} objectFit="cover" />
        ) : (
          <view key="figure" position="absolute" left={cover.width * 0.3} top={cover.height * 0.12} width={cover.width * 0.56} height={cover.width * 0.56} borderRadius={i % 2 === 0 ? cover.width * 0.28 : 8} backgroundColor="rgba(255, 255, 255, 0.24)" />
        )}
        <label position="absolute" left={10} bottom={8} value={RECORDS[i]} font={systemBoldFont(15)} color="#ffffff" />
        <OpticalView
          key="glare"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="60%"
          translationX={pose.tiltY * 1.6}
          backgroundColor="rgba(255, 255, 255, 0.8)"
          backgroundColorEnd="rgba(255, 255, 255, 0)"
          opacity={0.1 + (Math.abs(pose.tiltX) + Math.abs(pose.tiltY)) / 90}
        />
      </OpticalView>
    </view>;
  }

  private renderDisc(size: number, ink: string): void {
    const ring = (key: string, across: number, color: string): void => {
      <view key={key} position="absolute" left={(size - across) / 2} top={(size - across) / 2} width={across} height={across} borderRadius={across / 2} backgroundColor={color} />;
    };
    ring('disc', size, '#101014');
    ring('groove-1', size * 0.88, '#1c1c22');
    ring('groove-2', size * 0.86, '#101014');
    ring('groove-3', size * 0.68, '#1c1c22');
    ring('groove-4', size * 0.66, '#101014');
    ring('paper', size * 0.38, ink);
    <label key="side" position="absolute" left={0} top={size * 0.36} width={size} textAlign="center" value="A 面" font={systemFont(11)} color="#ffffff" />;
    ring('hole', 9, '#e9e9ee');
  }
}

const holds = (rect: Rect, x: number, y: number): boolean =>
  x >= rect.left && x <= rect.left + rect.width && y >= rect.top && y <= rect.top + rect.height;
