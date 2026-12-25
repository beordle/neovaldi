import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { demoReply } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { bumpOn, dropWidth, gapBetween, moved, Rect, rectAt, shortened } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState } from './LiquidIdea';

/** A piece of context: a passage, or several kneaded into one. */
interface Morsel {
  id: number;
  titles: readonly string[];
  /** Where it floats, before the finger's travel. */
  rect: Rect;
  /** In the composer, as a bump on it. */
  eaten: boolean;
}

interface FeedState extends LiquidIdeaState {
  morsels: readonly Morsel[];
  held?: number;
  dx: number;
  dy: number;
}

const HEIGHT = 42;
/** Let go of within this of the composer, a drop is drawn in. */
const PULL_OF_MOTHER = 70;
const MOST_EATEN = 3;

const titleOf = (morsel: Morsel): string => morsel.titles.map(title => shortened(title, 6)).join(' ↔ ');

/** C: what the agent is to know is pulled out of the page and fed to the composer. */
export class FeedIdea extends LiquidIdea<FeedState> {
  state: FeedState = { draft: '', editing: false, morsels: [], dx: 0, dy: 0 };
  protected readonly sample = '讲讲这个';

  private nextId = 1;
  private readonly answer = new GlassTask(this);
  private readonly settleTask = new GlassTask(this);
  private readonly drags = new Map<number, DragGesture>();
  private pulled?: number;

  private readonly pulls: PassagePulls = {
    onPick: key => {
      // A tap feeds the passage without the way there.
      const id = this.condense(key);
      if (id !== undefined) {
        this.settleTask.after(30, () => this.eat(id));
      }
    },
    onPullBegin: key => {
      this.pulled = this.condense(key);
      this.put({ held: this.pulled, dx: 0, dy: 0 });
    },
    onPullMove: (_, sample) => this.pulled !== undefined && this.put({ dx: sample.deltaX, dy: sample.deltaY }),
    onPullEnd: () => this.pulled !== undefined && this.letGo(this.pulled),
  };

  onCreate(): void {
    super.onCreate();
    this.viewModel.takePulls(this.pulls);
  }

  onDestroy(): void {
    this.viewModel.takePulls(undefined);
  }

  /** Makes a drop of the passage `key`, where it is on the page. */
  private condense(key: string): number | undefined {
    const { passages, offset } = this.viewModel.place.current;
    const passage = passages.find(candidate => candidate.key === key);
    if (passage === undefined) {
      return undefined;
    }
    const id = this.nextId++;
    const titles = [passage.title];
    const width = dropWidth(shortened(passage.title, 6));
    const rect = rectAt(56 + width / 2, passage.y - offset + 14, width, HEIGHT);
    this.put({ morsels: [...this.state.morsels, { id, titles, rect, eaten: false }] });
    return id;
  }

  private change(id: number, change: Partial<Morsel>): Morsel[] {
    return this.state.morsels.map(morsel => (morsel.id === id ? { ...morsel, ...change } : morsel));
  }

  private eat(id: number): void {
    const eaten = this.state.morsels.filter(morsel => morsel.eaten && morsel.id !== id);
    // Full: the oldest is let go of for the new one.
    const out = eaten.length >= MOST_EATEN ? eaten[0].id : undefined;
    this.flow(
      { morsels: this.change(id, { eaten: true }).filter(morsel => morsel.id !== out), held: undefined, dx: 0, dy: 0 },
      GlassMotion.bouncy,
    );
  }

  /** The finger lifts: into the composer, into another drop, or left where it is. */
  private letGo(id: number): void {
    const morsel = this.state.morsels.find(candidate => candidate.id === id);
    if (morsel === undefined) {
      return;
    }
    const rect = moved(this.placeOf(morsel), this.state.dx, this.state.dy);
    const wasEaten = morsel.eaten;
    if (gapBetween(rect, this.mother) < (wasEaten ? 14 : PULL_OF_MOTHER)) {
      this.eat(id);
      return;
    }
    if (wasEaten) {
      // Torn off the composer: it is no longer meant.
      this.flow({ morsels: this.state.morsels.filter(candidate => candidate.id !== id), held: undefined, dx: 0, dy: 0 });
      return;
    }
    const other = this.state.morsels.find(c => c.id !== id && !c.eaten && gapBetween(rect, c.rect) < 12);
    if (other !== undefined) {
      const titles = [...other.titles, ...morsel.titles];
      const joined: Morsel = { ...other, titles };
      const width = Math.min(this.mother.width, dropWidth(titleOf(joined)));
      const left = Math.min(other.rect.left, this.mother.left + this.mother.width - width);
      this.flow(
        {
          morsels: this.state.morsels
            .filter(c => c.id !== id)
            .map(c => (c.id === other.id ? { ...joined, rect: { ...other.rect, left, width } } : c)),
          held: undefined,
          dx: 0,
          dy: 0,
        },
        GlassMotion.bouncy,
      );
      return;
    }
    this.put({ morsels: this.change(id, { rect }), held: undefined, dx: 0, dy: 0 });
  }

  private placeOf(morsel: Morsel): Rect {
    if (!morsel.eaten) {
      return morsel.rect;
    }
    const eaten = this.state.morsels.filter(candidate => candidate.eaten);
    const share = (this.mother.width - 40) / eaten.length;
    const width = Math.min(share - 14, dropWidth(titleOf(morsel), 26));
    return bumpOn(this.mother, this.mother.left + 20 + share * (eaten.indexOf(morsel) + 0.5), width, 32, 40);
  }

  private dragOf(id: number): DragGesture {
    let drag = this.drags.get(id);
    if (drag === undefined) {
      drag = new DragGesture(this, {
        begins: 'move',
        onBegin: () => this.put({ held: id, dx: 0, dy: 0 }),
        onMove: sample => this.put({ dx: sample.deltaX, dy: sample.deltaY }),
        onEnd: () => this.letGo(id),
      });
      this.drags.set(id, drag);
    }
    return drag;
  }

  protected onSend(text: string): void {
    const eaten = this.state.morsels.filter(morsel => morsel.eaten);
    const about = eaten.length > 0 ? eaten.map(titleOf).join('、') : undefined;
    this.viewModel.say({ kind: 'sent', text, about });
    this.flow({ morsels: [] });
    this.answer.after(1200 * this.viewModel.slowness, () => this.viewModel.say(demoReply(about)));
  }

  onRender(): void {
    const { morsels, held, dx, dy } = this.state;
    const { palette } = this.viewModel;
    const mother = this.mother;
    const eaten = morsels.filter(morsel => morsel.eaten).length;
    this.renderMother(mother, eaten > 0 ? `问问这 ${eaten} 样…` : '把一段话横着拖下来喂我');
    morsels.forEach(morsel => {
      let rect = this.placeOf(morsel);
      if (morsel.id === held) {
        rect = moved(rect, dx, dy);
        const gap = gapBetween(rect, mother);
        if (!morsel.eaten && gap > 0 && gap < PULL_OF_MOTHER) {
          // The composer swells toward what comes near, so the two meet halfway.
          const near = 1 - gap / PULL_OF_MOTHER;
          this.renderDrop('mouth', bumpOn(mother, rect.left + rect.width / 2, Math.min(rect.width, 110), 34 * near, 40));
        }
      }
      this.renderDrop(`morsel-${morsel.id}`, rect, {
        label: titleOf(morsel),
        fontSize: morsel.eaten ? 13 : 15,
        color: morsel.eaten ? palette.mark : undefined,
        handlers: this.dragOf(morsel.id).handlers,
        accessibilityLabel: `上下文 ${titleOf(morsel)}`,
      });
    });
  }
}
