import { DragGesture, DragSample } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LightBeam } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MARGIN, Point, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { COOLING, Heat, lampAt } from './Glow';
import { angleTo, around, crossed, cutApart, distanceTo, nearestCut } from './LightGeometry';

interface Mark {
  id: number;
  from: Point;
  to: Point;
}

interface CutState {
  cuts: readonly boolean[];
  /** Counts the cuts, so that the edges of each are hot anew. */
  hot: readonly number[];
  finger?: Point;
  marks: readonly Mark[];
}

const TASKS: readonly { title: string; text: string }[] = [
  { title: '登录页', text: '慢网也能进' },
  { title: '头图', text: '换一张新的' },
  { title: '旧代码', text: '清掉三处' },
];
const HEIGHT = 128;
/** Out of the reach of a neck. */
const GAP = 24;
/** A mark is as long as the finger went meanwhile, but not shorter than this. */
const LEAST_MARK = 9;
const MOST_MARKS = 24;
const WHOLE: readonly boolean[] = TASKS.slice(1).map(() => false);

/** A laser that cuts one piece of work into several: the edges glow white, then red, and go out as they cool. */
export class CutPlay extends LiquidPlay<CutState> {
  state: CutState = { cuts: WHOLE, hot: WHOLE.map(() => 0), marks: [] };

  private readonly cooling = new GlassTask(this);
  private id = 0;
  private entered?: Point;

  private readonly drag = new DragGesture(this, {
    onBegin: sample => {
      this.entered = { x: sample.x, y: sample.y };
      this.cooling.cancel();
      this.put({ finger: this.entered, marks: [] });
    },
    onMove: sample => this.follow(sample),
    onEnd: () => {
      this.entered = undefined;
      this.setState({ finger: undefined });
      this.cooling.after(COOLING * 1000 * this.viewModel.slowness, () => this.setState({ marks: [] }));
    },
  });

  private get whole(): Rect {
    const { stage } = this.viewModel;
    return { left: MARGIN, top: stage.top + 110, width: stage.width - MARGIN * 2, height: HEIGHT };
  }

  private get pieces(): Rect[][] {
    return cutApart(this.whole, TASKS.length, this.state.cuts, GAP);
  }

  private follow({ x, y }: DragSample): void {
    const { cuts, hot, marks } = this.state;
    const finger = { x, y };
    const last = marks.length > 0 ? marks[marks.length - 1].to : this.entered;
    if (last !== undefined && distanceTo(last, finger) >= LEAST_MARK && this.overGlass(last, finger)) {
      this.put({ finger, marks: [...marks, { id: this.id++, from: last, to: finger }].slice(-MOST_MARKS) });
    } else {
      this.put({ finger });
    }
    if (this.entered !== undefined && crossed(this.whole, this.entered.y, y)) {
      const cut = nearestCut(this.whole, TASKS.length, cuts, x);
      // The next cut starts from here.
      this.entered = finger;
      if (cut !== undefined) {
        this.flow({ cuts: cuts.map((made, i) => made || i === cut), hot: hot.map((n, i) => (i === cut ? n + 1 : n)), marks: [] }, GlassMotion.bouncy);
      }
    }
  }

  private overGlass(from: Point, to: Point): boolean {
    const { top, height } = this.whole;
    return Math.max(from.y, to.y) > top && Math.min(from.y, to.y) < top + height;
  }

  private onJoin = (): void => this.flow({ cuts: WHOLE, marks: [] }, GlassMotion.settle);

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const pieces = this.pieces.length;
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      pieces === 1 ? '一件活，三样事' : `切成 ${pieces} 份，各走各的`,
      pieces === 1 ? '从上往下划过那块玻璃，把它切开。' : '还能再切；点底下的按钮，合回一件。',
    );
    <view key="laser" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel="激光" {...this.drag.handlers} />;
  }

  protected renderGlass(): void {
    const { stage, palette, slowness } = this.viewModel;
    const { cuts, hot, finger, marks } = this.state;
    const pieces = this.pieces;
    const parts = pieces.reduce<Rect[]>((all, piece) => all.concat(piece), []);
    // A part each, so that a cut takes no glass away and makes none: parts that touch are one.
    parts.forEach((part, i) => {
      const piece = pieces.find(each => each.indexOf(part) >= 0) ?? [part];
      const whole = around(piece);
      // Parts of one piece all have its whole outline, or their round corners would show inside it.
      this.renderDrop(`part-${i}`, piece[0] === part ? whole : { left: whole.left + 30, top: whole.top + 40, width: 0, height: 0 }, { borderRadius: 26 });
    });
    parts.forEach((part, i) => {
      <view key={`text-${i}`} position="absolute" {...part} justifyContent="center" alignItems="center" touchEnabled={false}>
        <label value={TASKS[i].title} font={systemBoldFont(18)} color={palette.ink} />
        <label value={TASKS[i].text} font={systemFont(13)} color={palette.dimInk} marginTop={6} />
      </view>;
    });
    if (pieces.length > 1) {
      this.renderDrop('join', { left: stage.width / 2 - 52, top: this.whole.top + HEIGHT + 60, width: 104, height: 44 }, { label: '合回去', onTap: this.onJoin });
    }
    cuts.forEach((made, i) => {
      if (made) {
        const left = parts[i];
        const right = parts[i + 1];
        const top = left.top + 12;
        <Heat key={`left-${i}-${hot[i]}`} from={{ x: left.left + left.width, y: top }} angle={90} length={HEIGHT - 24} slowness={slowness} />;
        <Heat key={`right-${i}-${hot[i]}`} from={{ x: right.left, y: top }} angle={90} length={HEIGHT - 24} slowness={slowness} />;
      }
    });
    marks.forEach(({ id, from, to }) => {
      <Heat key={`mark-${id}`} from={from} angle={angleTo(from, to)} length={distanceTo(from, to)} waist={2.4} slowness={slowness} />;
    });
    if (finger !== undefined) {
      const lens = { x: stage.width / 2, y: stage.top + 6 };
      <LightBeam
        key="beam"
        {...lampAt(lens)}
        lightColor={palette.danger}
        lightAngle={angleTo(lens, finger)}
        lightReach={distanceTo(lens, finger)}
        lightPower={2.4}
        lightWaist={1.3}
        lightThroughGlass={false}
      />;
    }
  }
}
