import { DragGesture, DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { FLAT, Pose } from '../wall/WallGeometry';
import { StickerPlace, topmostAt } from './StickerGeometry';

export interface StickerPlayState {
  /** The sticker a finger has hold of, and where its middle is. */
  held?: { index: number; at: Point };
  /** How the one that is held swings. */
  swing: Pose;
  /** The sticker a light runs over, and how far it has got. */
  gleaming?: number;
  gleam: number;
}

export const STICKER_PLAY_START: StickerPlayState = { swing: FLAT, gleam: 0 };

const GLEAM = { stiffness: 46, damping: 14 };
/** A finger that has not moved for this long holds a sticker still. */
const STILL_MS = 70;
const SWING = 2.2;
const MOST_SWING = 34;

/** Stickers on a table, which a finger picks up, carries and lets go. */
export abstract class StickerPlay<State extends StickerPlayState, ViewModel extends LiquidDropsViewModel = LiquidDropsViewModel> extends LiquidPlay<
  State,
  ViewModel
> {
  /** Where each sticker lies, those on top last; undefined for one that cannot be picked up. */
  protected abstract places(): readonly (StickerPlace | undefined)[];
  /** A sticker was let go of at `at`, going the way of `release`. Runs in an animation. */
  protected abstract onDrop(index: number, at: Point, release: DragRelease): void;
  protected onCarry(_index: number, _sample: DragSample): void {}
  /** A finger that has hold of no sticker. */
  protected onStray(_from: Point, _sample: DragSample): void {}
  protected onStrayEnd(_from: Point, _release: DragRelease): void {}

  private from: Point = { x: 0, y: 0 };
  private grabbed?: { index: number; at: Point };
  private last: Point = { x: 0, y: 0 };
  private readonly still = new GlassTask(this);

  protected readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onBegin: ({ x, y, downX, downY }) => {
      this.from = { x: downX, y: downY };
      this.last = { x: 0, y: 0 };
      const places = this.places();
      const index = topmostAt(this.from, places);
      const place = index === undefined ? undefined : places[index];
      this.grabbed = index === undefined || place === undefined ? undefined : { index, at: { x: place.x + x - downX, y: place.y + y - downY } };
      if (this.grabbed !== undefined) {
        this.put({ held: this.grabbed } as Partial<State>);
      }
    },
    onMove: sample => {
      if (this.grabbed === undefined) {
        this.onStray(this.from, sample);
        return;
      }
      const { index, at } = this.grabbed;
      this.put({ held: { index, at: { x: at.x + sample.deltaX, y: at.y + sample.deltaY } } } as Partial<State>);
      // It hangs back from the way it is taken.
      const swing = {
        tiltX: clamp(-(sample.deltaY - this.last.y) * SWING, -MOST_SWING, MOST_SWING),
        tiltY: clamp((sample.deltaX - this.last.x) * SWING, -MOST_SWING, MOST_SWING),
      };
      this.last = { x: sample.deltaX, y: sample.deltaY };
      this.flow({ swing } as Partial<State>, GlassMotion.release);
      this.still.after(STILL_MS, () => this.flow({ swing: FLAT } as Partial<State>, GlassMotion.bouncy));
      this.onCarry(index, sample);
    },
    onEnd: release => {
      this.still.cancel();
      const { grabbed } = this;
      this.grabbed = undefined;
      if (grabbed === undefined) {
        this.onStrayEnd(this.from, release);
        return;
      }
      this.put({ held: undefined, swing: FLAT } as Partial<State>);
      this.onDrop(grabbed.index, { x: grabbed.at.x + release.deltaX, y: grabbed.at.y + release.deltaY }, release);
    },
  });

  /** A light runs over sticker `index`, once it is there. */
  protected gleamOver(index: number): void {
    this.put({ gleaming: index, gleam: 0 } as Partial<State>);
    this.flow({ gleam: 1 } as Partial<State>, GLEAM);
  }
}
