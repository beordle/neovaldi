import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { dropWidth, MARGIN, Point, rectAt } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';
import { dropAt, petalAt, petals } from './PlayGeometry';

interface BloomState {
  at: Point;
  phase: 'closed' | 'bud' | 'open' | 'told';
  chosen?: number;
}

const PETALS: readonly { icon: GlassIconName; label: string }[] = [
  { icon: 'heart', label: '喜欢' },
  { icon: 'chat', label: '追问' },
  { icon: 'search', label: '查一查' },
  { icon: 'swap', label: '换个说法' },
  { icon: 'star', label: '收藏' },
];
const RADIUS = 80;
const HOLD_MS = 170;
/** A finger that travels this far before the hold is over was not holding. */
const STILL = 12;

/** Held anywhere, the page grows a drop under the finger that opens into petals; the finger slides to one and lets go. */
export class BloomPlay extends LiquidPlay<BloomState> {
  state: BloomState = { at: { x: 200, y: 400 }, phase: 'closed' };

  private readonly story = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'touch',
    onBegin: ({ x, y }) => this.hold({ x, y }),
    onMove: ({ deltaX, deltaY }) => {
      const { phase } = this.state;
      if (phase === 'open') {
        const chosen = petalAt(deltaX, deltaY, PETALS.length);
        if (chosen !== this.state.chosen) {
          this.flow({ chosen }, GlassMotion.bouncy);
        }
      } else if (phase === 'closed' && Math.hypot(deltaX, deltaY) > STILL) {
        this.story.cancel();
      }
    },
    onEnd: () => this.letGo(),
  });

  private hold(finger: Point): void {
    const { stage } = this.viewModel;
    const room = RADIUS + 36;
    const at = { x: clamp(finger.x, room, stage.width - room), y: clamp(finger.y, stage.top + room, stage.height - room) };
    this.play(this.story, [
      // Nothing is out, so it moves there unseen, and by no spring.
      [0, () => this.put({ at, phase: 'closed', chosen: undefined })],
      [HOLD_MS, () => this.flow({ phase: 'bud' }, GlassMotion.bouncy)],
      [110, () => this.flow({ phase: 'open' }, GlassMotion.bouncy)],
    ]);
  }

  private letGo(): void {
    this.story.cancel();
    const chosen = this.state.phase === 'open' ? this.state.chosen : undefined;
    this.flow({ phase: chosen === undefined ? 'closed' : 'told', chosen }, GlassMotion.settle);
    if (chosen !== undefined) {
      this.play(this.story, [[1300, () => this.flow({ phase: 'closed' })]]);
    }
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const width = stage.width - MARGIN * 2;
    this.renderCard('one', { left: MARGIN, top: stage.top + 14, width, height: 112 }, '菜单跟着手指长', '按住任何一处不放，那里会冒出一滴，再开成五瓣。手指不用抬，滑向哪瓣，哪瓣就鼓起来，松手就选它。');
    this.renderCard('two', { left: MARGIN, top: stage.top + 138, width, height: 94 }, '练熟了可以不看', '每一瓣的方向是固定的：往上是喜欢，往右上是追问。按住、一滑、松手，一下就完。');
    <view
      key="press"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      accessibilityLabel="按住这里"
      {...this.drag.handlers}
    />;
  }

  protected renderGlass(): void {
    const { palette } = this.viewModel;
    const { at, phase, chosen } = this.state;
    const open = phase === 'open';
    const told = phase === 'told' && chosen !== undefined ? PETALS[chosen].label : undefined;
    petals(at, PETALS.length, RADIUS).forEach((point, i) => {
      const { icon, label } = PETALS[i];
      const toward = chosen === i;
      this.renderDrop(label, dropAt(open ? point : at, open ? (toward ? 66 : 48) : 0), {
        content: open
          ? () => <GlassIcon name={icon} size={toward ? 28 : 22} color={toward ? palette.mark : palette.ink} />
          : undefined,
      });
    });
    // The middle leans to what is chosen, and is joined to it.
    const lean = chosen === undefined ? at : petals(at, PETALS.length, 24)[chosen];
    const middle =
      told !== undefined
        ? rectAt(at.x, at.y, dropWidth(told, 40), 46)
        : open
          ? dropAt(lean, chosen === undefined ? 40 : 52)
          : dropAt(at, phase === 'bud' ? 72 : 0);
    this.renderDrop('middle', middle, { label: told, color: palette.mark });
  }
}
