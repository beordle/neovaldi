import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { DragGesture, DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { CardPack, HoloCard, LightBurst } from 'glass_kit/src/GlassEffects.generated';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { followHostReducedMotion } from 'glass_kit/src/GlassReducedMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { Point, Rect } from '../liquid/LiquidGeometry';
import {
  around,
  cameOff,
  CARD_TALL,
  cuts,
  goesOn,
  onPack,
  openedBy,
  PACK_ROOM,
  PACK_TALL,
  PackStage,
  packStage,
  thrown,
} from './PackGeometry';
import { CARD_BACK, CARDS_IN_PACK, Pack } from './Packs';

export interface PackPlayViewModel {
  pack: Pack;
  /** What it is played in. */
  area: Rect;
  /** Animations run this many times as slow. */
  slowness: number;
}

/** `sealed` until the pack gives way, `opening` while it comes apart, then the cards one after another. */
type Phase = 'sealed' | 'opening' | 'cards';

interface PackPlayState {
  phase: Phase;
  /** Of the pack's effect, 0 to 1. */
  progress: number;
  origin: Point;
  angle: number;
  /** Which card is on top, and where the one before it was thrown. */
  top: number;
  gone: { x: number; y: number; turn: number };
  /** Where the finger has the top card, and which way it leans, in degrees. */
  held: Point;
  lean: Point;
  /** The rare card: whether its face is up, and how far it is on its way round. */
  faceUp: boolean;
  turn: number;
  burst: number;
  sweep: number;
  /** The pack trembles while it is charged. */
  shake: Point;
}

const STILL: Point = { x: 0, y: 0 };
const SEALED: PackPlayState = {
  phase: 'sealed',
  progress: 0,
  origin: { x: 0.5, y: 0.5 },
  angle: -0.6,
  top: 0,
  gone: { x: 0, y: 0, turn: 0 },
  held: STILL,
  lean: STILL,
  faceUp: false,
  turn: 0,
  burst: 0,
  sweep: 0,
  shake: STILL,
};

const RARE = CARDS_IN_PACK - 1;
/** How long each pack takes to come apart by itself, from sealed, in seconds. */
const OPENING_SECONDS = { tear: 1.15, slash: 1.05, burst: 1.5, burn: 1.9, peel: 1.1 } as const;
const CHARGE_SECONDS = 1.15;
const CHARGED = 0.5;
const SHAKE_MS = 34;
/** The cards come up before the last of the pack is gone. */
const CARDS_AT = 0.72;
const HALF_TURN_SECONDS = 0.17;
/** Edge on: the engine tilts no further, and at this the two faces are changed. */
const EDGE_ON = 80;
const MOST_LEAN = 17;
const THROW = 84;
const TAP = 8;

/** One pack to open by hand, and the cards in it to go through. */
export class PackPlay extends StatefulComponent<PackPlayViewModel, PackPlayState> {
  state: PackPlayState = SEALED;

  private readonly reducedMotion = followHostReducedMotion();
  private readonly next = new GlassTask(this);
  private readonly shaking = new GlassTask(this);
  /** What the finger that is down does, decided where it lands: a pack that gives way under it is let go. */
  private grip: 'none' | 'pack' | 'card' = 'none';
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.settle,
    onBegin: sample => this.onBegin(sample),
    onMove: sample => this.onMove(sample),
    onEnd: release => this.onEnd(release),
  });

  private get stage(): PackStage {
    return packStage(this.viewModel.area);
  }

  private timed(seconds: number, curve: AnimationCurve, change: Partial<PackPlayState>): void {
    this.animate({ duration: seconds * this.viewModel.slowness, curve, beginFromCurrentState: true }, () => this.setState(change as PackPlayState));
  }
  private sprung(change: Partial<PackPlayState>, spring = GlassMotion.settle): void {
    animateChange(this, spring, () => this.setState(change as PackPlayState));
  }

  // --- The pack ---

  private onBegin({ x, y }: DragSample): void {
    if (this.state.phase !== 'sealed') {
      this.grip = this.state.phase === 'cards' ? 'card' : 'none';
      if (this.grip === 'card') {
        this.lean({ x, y });
      }
      return;
    }
    this.grip = 'pack';
    const origin = onPack(this.stage, { x, y });
    switch (this.viewModel.pack.opening) {
      case 'burst':
        this.setState({ origin });
        this.charge();
        return;
      case 'burn':
        this.setState({ origin });
        this.open();
        return;
      default:
        this.lean({ x, y });
    }
  }

  private onMove({ x, y, deltaX, deltaY }: DragSample): void {
    if (this.grip === 'card') {
      this.setState({ held: this.isRare() ? STILL : { x: deltaX, y: deltaY } });
      this.lean({ x, y });
      return;
    }
    if (this.grip !== 'pack') {
      return;
    }
    const { opening } = this.viewModel.pack;
    if (opening === 'slash') {
      if (cuts(deltaX, deltaY)) {
        this.setState({ angle: Math.atan2(deltaY, deltaX), origin: onPack(this.stage, { x: x - deltaX / 2, y: y - deltaY / 2 }) });
        this.open();
      }
      return;
    }
    const progress = openedBy(opening, deltaX, deltaY, this.stage.packWidth);
    if (progress > 0) {
      this.setState({ progress });
      if (cameOff(opening, progress)) {
        this.open(progress);
      }
    }
  }

  private onEnd({ deltaX, deltaY, flickX, flickY }: DragRelease): void {
    const grip = this.grip;
    this.grip = 'none';
    if (grip === 'card') {
      const x = deltaX + flickX;
      const y = deltaY + flickY;
      const tapped = Math.hypot(deltaX, deltaY) < TAP;
      if (tapped || (!this.isRare() && Math.hypot(x, y) > THROW)) {
        this.onNext(tapped ? 0 : x, tapped ? 0 : y);
      } else {
        this.sprung({ held: STILL, lean: STILL }, GlassMotion.bouncy);
      }
      return;
    }
    if (grip !== 'pack') {
      return;
    }
    this.next.cancel();
    this.shaking.cancel();
    const { opening } = this.viewModel.pack;
    const progress = openedBy(opening, deltaX, deltaY, this.stage.packWidth);
    if (goesOn(opening, progress)) {
      this.open(progress);
    } else {
      this.sprung({ progress: 0, lean: STILL, shake: STILL });
    }
  }

  /** Held, it cracks; held long enough, it goes off. */
  private charge(): void {
    this.timed(CHARGE_SECONDS, AnimationCurve.EaseIn, { progress: CHARGED });
    this.next.after(CHARGE_SECONDS * 1000 * this.viewModel.slowness, () => this.open(CHARGED));
    this.shake(1);
  }
  private shake(step: number): void {
    if (this.reducedMotion.current) {
      return;
    }
    const much = Math.min(step * 0.16, 4.5);
    this.setState({ shake: { x: Math.sin(step * 2.4) * much, y: Math.cos(step * 3.1) * much * 0.7 } });
    this.shaking.after(SHAKE_MS, () => this.shake(step + 1));
  }

  /** It comes apart by itself, from `already` on. */
  private open(already = 0): void {
    this.grip = 'none';
    this.shaking.cancel();
    const { pack, slowness } = this.viewModel;
    if (this.reducedMotion.current) {
      this.next.cancel();
      this.setState({ ...SEALED, phase: 'cards', progress: 1 });
      return;
    }
    const seconds = OPENING_SECONDS[pack.opening] * (1 - already);
    this.setState({ phase: 'opening', shake: STILL });
    this.timed(seconds, pack.opening === 'burst' ? AnimationCurve.EaseOut : AnimationCurve.EaseInOut, { progress: 1, lean: STILL, burst: 1 });
    this.next.after(seconds * CARDS_AT * 1000 * slowness, () => {
      this.sprung({ phase: 'cards' }, GlassMotion.bouncy);
      this.next.after(seconds * (1 - CARDS_AT) * 1000 * slowness, () => this.setState({ burst: 0 }));
    });
  }

  // --- The cards ---

  private isRare(): boolean {
    return this.state.top === RARE;
  }

  /** The card leans to where the finger presses it. */
  private lean({ x, y }: Point): void {
    const { middle, cardWidth } = this.stage;
    const { held } = this.state;
    const across = clamp((x - middle.x - held.x) / (cardWidth / 2), -1, 1);
    const down = clamp((y - middle.y - held.y) / ((cardWidth * CARD_TALL) / 2), -1, 1);
    this.sprung({ lean: { x: -down * MOST_LEAN, y: across * MOST_LEAN } }, GlassMotion.press);
  }

  private onNext = (dx = 0, dy = 0): void => {
    const { phase, top, faceUp } = this.state;
    const { area } = this.viewModel;
    if (phase === 'sealed') {
      this.open();
    } else if (phase !== 'cards') {
      return;
    } else if (top < RARE) {
      this.sprung({ top: top + 1, gone: thrown(dx, dy, Math.max(area.width, area.height)), held: STILL, lean: STILL }, GlassMotion.dismiss);
    } else if (!faceUp) {
      this.turnOver();
    } else {
      this.sprung({ held: STILL, lean: STILL }, GlassMotion.bouncy);
    }
  };

  private turnOver(): void {
    if (this.reducedMotion.current) {
      this.setState({ faceUp: true, lean: STILL });
      return;
    }
    this.timed(HALF_TURN_SECONDS, AnimationCurve.EaseIn, { turn: EDGE_ON, lean: STILL });
    this.next.after(HALF_TURN_SECONDS * 1000 * this.viewModel.slowness, () => {
      this.setState({ faceUp: true, turn: -EDGE_ON, burst: 0, sweep: 0 });
      // From the next turn on, so that the new face is there, edge on, before it comes round.
      this.next.after(0, () => {
        this.sprung({ turn: 0 }, GlassMotion.bouncy);
        this.timed(1.3, AnimationCurve.EaseOut, { burst: 1, sweep: 1 });
      });
    });
  }

  private onButton = (): void => {
    if (this.state.phase === 'cards' && this.state.faceUp) {
      this.next.cancel();
      this.setState(SEALED);
    } else {
      this.onNext();
    }
  };

  // --- What is seen ---

  onRender(): void {
    const { pack, area } = this.viewModel;
    const { phase, faceUp } = this.state;
    const button = phase !== 'cards' ? '直接打开' : !this.isRare() ? '下一张' : faceUp ? '再拆一包' : '翻开';
    <view position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel={`${pack.name}，${pack.hint}`} {...this.drag.handlers}>
      {this.renderLight()}
      {phase === 'sealed' && this.state.progress === 0 ? undefined : this.renderCards()}
      {phase === 'cards' ? undefined : this.renderPack()}
    </view>;
    <layout key="button" position="absolute" left={area.left} top={area.top + area.height + 6} width={area.width} alignItems="center">
      <GlassPillButton label={button} onTap={this.onButton} />
    </layout>;
  }

  private renderLight(): void {
    const { phase, burst, faceUp } = this.state;
    if (phase === 'sealed') {
      return;
    }
    const { pack } = this.viewModel;
    const { middle, cardWidth } = this.stage;
    const side = cardWidth * 2.7;
    const rare = phase === 'cards' && this.isRare();
    <LightBurst
      key="light"
      position="absolute"
      {...around(middle, side, side)}
      touchEnabled={false}
      color={pack.light}
      color2={pack.glow}
      rays={rare ? (faceUp ? 0.9 : 0.6) : 0.3}
      sparks={rare ? 0.9 : 0.35}
      burst={burst}
    />;
  }

  private renderPack(): void {
    const { pack } = this.viewModel;
    const { progress, origin, angle, lean, shake } = this.state;
    const { middle, packWidth } = this.stage;
    const box = around(middle, packWidth * PACK_ROOM, packWidth * PACK_TALL * PACK_ROOM);
    <OpticalView
      key="pack"
      position="absolute"
      {...box}
      translationX={shake.x}
      translationY={shake.y}
      tiltX={lean.x * 0.6}
      tiltY={lean.y * 0.6}
      touchEnabled={false}
    >
      <CardPack
        width="100%"
        height="100%"
        image={pack.wrapper}
        opening={pack.opening}
        progress={progress}
        color={pack.color}
        color2={pack.light}
        room={PACK_ROOM}
        originX={origin.x}
        originY={origin.y}
        angle={angle}
      />
    </OpticalView>;
  }

  /** The top card, the one under it, and the one just thrown while it flies. */
  private renderCards(): void {
    const { top } = this.state;
    for (let i = Math.min(top + 1, RARE); i >= Math.max(top - 1, 0); i--) {
      this.renderCard(i);
    }
  }

  private renderCard(i: number): void {
    const { pack } = this.viewModel;
    const { phase, top, gone, held, lean, faceUp, turn, sweep } = this.state;
    const { middle, cardWidth, packWidth } = this.stage;
    const height = cardWidth * CARD_TALL;
    const rare = i === RARE;
    const onTop = i === top;
    const flown = i < top;
    // In the pack they are smaller than it is.
    const inside = phase === 'cards' ? 1 : (packWidth * 0.84) / cardWidth;
    const scale = inside * (onTop || flown ? 1 : 0.94);
    <view
      key={`card-${i}`}
      position="absolute"
      {...around(middle, cardWidth, height)}
      translationX={flown ? gone.x : onTop ? held.x : 0}
      translationY={flown ? gone.y : onTop ? held.y : phase === 'cards' ? 12 : 0}
      rotation={flown ? gone.turn : onTop ? (held.x / cardWidth) * 0.18 : 0}
      scaleX={scale}
      scaleY={scale}
      touchEnabled={false}
    >
      <OpticalView
        width="100%"
        height="100%"
        tiltX={onTop ? lean.x : 0}
        tiltY={onTop ? (rare && turn !== 0 ? turn : lean.y) : 0}
        borderRadius={cardWidth * 0.05}
        hasShadow
        shadowBlur={26}
        shadowOffsetY={14}
        shadowColor="rgba(0, 0, 0, 0.5)"
      >
        <HoloCard
          width="100%"
          height="100%"
          borderRadius={cardWidth * 0.05}
          image={rare && !faceUp ? CARD_BACK : pack.cards[i]}
          finish={rare && faceUp ? pack.finish : 'aurora'}
          shine={rare ? (faceUp ? 1 : 0.7) : 0.35}
          sweep={rare ? sweep : 0}
        />
      </OpticalView>
    </view>;
  }
}
