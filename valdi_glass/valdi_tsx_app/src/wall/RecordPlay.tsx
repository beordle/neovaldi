import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { centreOf, MARGIN, Point, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { drawnTo, FLAT } from './WallGeometry';

interface RecordState {
  finger?: Point;
  open?: number;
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
export class RecordPlay extends LiquidPlay<RecordState> {
  state: RecordState = { turns: 0 };

  private readonly turning = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: ({ x, y }) => this.follow(x, y),
    onMove: ({ x, y }) => this.follow(x, y),
    onEnd: ({ x, y, deltaX, deltaY }) => {
      const tapped = Math.hypot(deltaX, deltaY) < TAP ? this.covers().findIndex(cover => holds(cover, x, y)) : -1;
      this.flow({ finger: undefined, ...(tapped >= 0 ? { open: tapped } : {}) }, GlassMotion.bouncy);
      if (tapped >= 0) {
        this.turn();
      }
    },
  });
  private follow(x: number, y: number): void {
    this.flow({ finger: { x, y } }, { ...GlassMotion.settle, ...FOLLOW });
  }
  private close = (): void => {
    this.turning.cancel();
    this.flow({ open: undefined });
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

  protected renderPage(): void {
    const { stage, palette } = this.viewModel;
    const { finger, open, turns } = this.state;
    const middle = { x: stage.width / 2 - 34, y: stage.top + (stage.height - stage.top) / 2 - 20 };
    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={open === undefined} accessibilityLabel="唱片墙" {...this.drag.handlers}>
      {this.covers().forEach((cover, i) => {
        const at = centreOf(cover);
        const drawn = finger === undefined ? { ...FLAT, dx: 0, dy: 0, scale: 1 } : drawnTo(finger, at, REACH);
        const out = open === i;
        this.renderCover(
          i,
          cover,
          out ? { ...FLAT, dx: middle.x - at.x, dy: middle.y - at.y, scale: OPEN_SIZE / cover.width } : drawn,
          out ? 100 : Math.round(drawn.scale * 50) - 50,
          open === undefined || out ? 1 : 0.28,
        );
      })}
    </view>;
    if (open !== undefined) {
      // Behind the cover on the page, so it is drawn on the way out of its right side.
      const disc = OPEN_SIZE * 0.94;
      <view key="close" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel="放回去" onTap={this.close} />;
      <view key="slot" position="absolute" left={middle.x + OPEN_SIZE / 2} top={middle.y - disc / 2} width={disc / 2} height={disc} slowClipping touchEnabled={false}>
        <view position="absolute" left={-disc / 2 + 4} top={0} width={disc} height={disc} rotation={turns * Math.PI * 2}>
          {this.renderDisc(disc, INKS[open % INKS.length])}
        </view>
      </view>;
      <label key="name" position="absolute" left={0} top={middle.y + OPEN_SIZE / 2 + 18} width="100%" textAlign="center" value={`正在播放 · ${RECORDS[open]}`} font={systemBoldFont(18)} color={palette.ink} />;
    }
  }

  protected renderGlass(): void {}

  private renderCover(i: number, cover: Rect, pose: ReturnType<typeof drawnTo>, zIndex: number, opacity: number): void {
    const ink = INKS[i % INKS.length];
    <view key={`cover-${i}`} position="absolute" {...cover} zIndex={zIndex} translationX={pose.dx} translationY={pose.dy} scaleX={pose.scale} scaleY={pose.scale} opacity={opacity} touchEnabled={false}>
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
