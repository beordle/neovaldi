import { DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Point, Rect } from '../liquid/LiquidGeometry';
import { SiteGlow } from '../sites/SiteGlow';
import { siteAt } from '../sites/Sites';
import { GlassShell } from '../wall/GlassShell';
import { FLAT } from '../wall/WallGeometry';
import { Sticker } from './Sticker';
import { cellAt, COMES_OFF, jitter, peeledBy, STICKER, StickerPlace } from './StickerGeometry';
import { STICKER_PLAY_START, StickerPlay, StickerPlayState } from './StickerPlay';
import { STICKER_LABELS, STICKERS } from './Stickers';

interface PeelState extends StickerPlayState {
  site: number;
  /** Where on the page each sticker is that was stuck on it, with those stuck later on top. */
  stuck: readonly { sticker: number; at: Point }[];
  /** How far the one that is held is peeled, and whether it has come off. */
  fold: number;
  foldAngle: number;
  off: boolean;
}

const COLUMNS = 6;
const SHEET_HEIGHT = 136;
/** One in the hand is still bent a little by the air. */
const FLUTTERS = 0.14;

/** A sheet of stickers to peel off by their edge, and a page to stick them on. */
export class PeelPlay extends StickerPlay<PeelState> {
  state: PeelState = { ...STICKER_PLAY_START, site: 0, stuck: [], fold: 0, foldAngle: 0, off: false };

  private get sheet(): Rect {
    const { stage } = this.viewModel;
    return { left: 12, top: stage.height - Math.max(16, stage.bottomInset) - SHEET_HEIGHT, width: stage.width - 24, height: SHEET_HEIGHT };
  }
  private get page(): Rect {
    const { stage } = this.viewModel;
    const room = this.sheet.top - stage.top - 32;
    const width = Math.min(stage.width - 48, room / 1.5);
    return { left: (stage.width - width) / 2, top: stage.top + 16 + (room - width * 1.5) / 2, width, height: width * 1.5 };
  }
  private onSheet(sticker: number): StickerPlace {
    return { ...cellAt(sticker, COLUMNS, STICKERS.length / COLUMNS, this.sheet), scale: (Math.min(this.sheet.width / COLUMNS, 64) / STICKER) * 1.04, rotation: 0 };
  }
  private placeOf(sticker: number): StickerPlace {
    const stuck = this.state.stuck.find(one => one.sticker === sticker);
    return stuck === undefined ? this.onSheet(sticker) : { ...stuck.at, scale: 0.86, rotation: jitter(sticker, 9) * 0.3 };
  }

  protected places(): readonly StickerPlace[] {
    return STICKERS.map((_, i) => this.placeOf(i));
  }
  protected onCarry(index: number, { deltaX, deltaY }: DragSample): void {
    if (this.state.off) {
      return;
    }
    const { fold, foldAngle } = peeledBy(deltaX, deltaY, STICKER * this.placeOf(index).scale);
    if (fold < COMES_OFF) {
      this.put({ fold, foldAngle });
    } else {
      this.put({ foldAngle });
      this.flow({ off: true, fold: FLUTTERS }, GlassMotion.bouncy);
    }
  }
  protected onDrop(index: number, at: Point, _release: DragRelease): void {
    const { off, stuck } = this.state;
    if (!off) {
      this.put({ fold: 0 });
      return;
    }
    const { page } = this;
    const others = stuck.filter(({ sticker }) => sticker !== index);
    const onPage = at.x > page.left && at.x < page.left + page.width && at.y > page.top && at.y < page.top + page.height;
    this.put({ fold: 0, off: false, stuck: onPage ? [...others, { sticker: index, at }] : others });
    if (onPage) {
      this.gleamOver(index);
    }
  }
  private nextSite = (): void => this.put({ site: this.state.site + 1 });

  protected renderPage(): void {
    const { site: at, stuck, held, swing, fold, foldAngle, off, gleaming, gleam } = this.state;
    const { page, sheet } = this;
    const site = siteAt(at);
    <SiteGlow key="glow" light={site.light} tint={site.tint} />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <GlassShell
        key="page"
        rect={page}
        lift={0.5}
        glow={site.light}
        accessibilityLabel={`${site.name}，点一下换一个`}
        onTap={this.nextSite}
        content={(width, height) => {
          <image key="picture" src={site.picture} width={width} height={height} objectFit="cover" />;
        }}
      />
      <OpticalView
        key="sheet"
        position="absolute"
        {...sheet}
        borderRadius={24}
        backgroundColor="#e4e0f2"
        backgroundColorEnd="#b9b2da"
        gradAngle={150}
        hasShadow
        shadowBlur={26}
        shadowOffsetY={12}
        shadowColor="rgba(0, 0, 0, 0.5)"
        touchEnabled={false}
      />
      {STICKERS.forEach((name, i) => {
        const inHand = held?.index === i;
        const order = stuck.findIndex(({ sticker }) => sticker === i);
        const place = this.placeOf(i);
        const carried = inHand && off;
        if (order >= 0 || carried) {
          <Sticker key={`hollow-${i}`} name={name} place={this.onSheet(i)} hollow />;
        }
        <Sticker
          key={`sticker-${i}`}
          name={name}
          place={carried ? { ...held.at, scale: 1, rotation: 0 } : place}
          pose={carried ? swing : FLAT}
          lift={carried ? 1 : 0}
          // The crease is seen on the screen, and turns with the sticker.
          fold={inHand ? fold : 0}
          foldAngle={foldAngle - (carried ? 0 : place.rotation)}
          gleam={gleaming === i ? gleam : 0}
          zIndex={inHand ? 60 : order >= 0 ? 10 + order : 1}
          accessibilityLabel={`${STICKER_LABELS[name]}${order >= 0 ? '，贴好了' : ''}`}
        />;
      })}
    </view>;
  }

  protected renderGlass(): void {}
}
