import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { Pouch } from 'glass_kit/src/GlassEffects.generated';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { followHostReducedMotion } from 'glass_kit/src/GlassReducedMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { FLAT, Pose } from '../wall/WallGeometry';
import { Sticker } from './Sticker';
import { jitter, POUCH, StickerPlace } from './StickerGeometry';
import { POUCH_PRINTS, Series, SERIES } from './Stickers';

export interface StickerPackViewModel {
  series: Series;
  volume: number;
  place: StickerPlace;
  /** How it is held; left out, it lies flat or sways. */
  pose?: Pose;
  /** Sways by itself, this many degrees each way. Left out or 0, it is still. */
  sway?: number;
  /** Packs that differ in this do not sway in step. */
  swayPhase?: number;
  /** Another pack lies under it, a little askew. */
  piled?: boolean;
  /** How much of its top is torn off, from 0 to 1. */
  torn?: number;
  /** How far it is off the table, from 0 to 1. */
  lift?: number;
  opacity?: number;
  zIndex?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
}

const HERO: StickerPlace = { x: POUCH.width / 2, y: 118, scale: 1.36, rotation: -0.06 };
const INK = '#17122e';

/** One way across, in seconds. */
const SWAY_SECONDS = 2.3;

/** A blown-up pack of stickers, drawn at any size as it is at its own. */
export class StickerPack extends StatefulComponent<StickerPackViewModel, { x: number; y: number }> {
  /** The side it goes to about each axis, -1 or 1. */
  state = { x: this.viewModel.swayPhase !== undefined && this.viewModel.swayPhase % 2 === 1 ? -1 : 1, y: 1 };

  private readonly swaying = new GlassTask(this);
  private readonly reducedMotion = followHostReducedMotion();

  onCreate(): void {
    this.swayOrRest();
  }
  onViewModelUpdate(): void {
    this.swayOrRest();
  }

  private swayOrRest(): void {
    const { sway = 0, swayPhase = 0 } = this.viewModel;
    if (sway === 0 || this.reducedMotion.current) {
      this.swaying.cancel();
    } else if (!this.swaying.pending) {
      this.swaying.after(jitter(swayPhase, 11) * 500 + 500, () => this.swing(true));
    }
  }
  /**
   * Turns back about one axis, and half way through that about the other. Eased at both ends, each
   * goes as a sine does, so together they go round and never stop. The engine draws all of it.
   */
  private swing(aboutX: boolean): void {
    const seconds = SWAY_SECONDS * (1 + 0.16 * jitter(this.viewModel.swayPhase ?? 0, 12));
    const { x, y } = this.state;
    animateChange(this, { duration: seconds, curve: AnimationCurve.EaseInOut, beginFromCurrentState: true }, () => this.setState(aboutX ? { x: -x } : { y: -y }));
    this.swaying.after(seconds * 500, () => this.swing(!aboutX));
  }
  private get swayed(): Pose {
    const { sway = 0 } = this.viewModel;
    return sway === 0 || this.reducedMotion.current ? FLAT : { tiltX: this.state.x * sway * 0.7, tiltY: this.state.y * sway };
  }

  onRender(): void {
    const { series, volume, place, pose = this.swayed, piled = false, torn = 0, lift = 0, opacity = 1, zIndex, accessibilityLabel, onTap } = this.viewModel;
    <view
      position="absolute"
      left={place.x - POUCH.width / 2}
      top={place.y - POUCH.height / 2}
      {...POUCH}
      rotation={place.rotation}
      scaleX={place.scale}
      scaleY={place.scale}
      opacity={opacity}
      zIndex={zIndex}
      ignoreParentViewport
      accessibilityLabel={accessibilityLabel}
      onTap={onTap}
      touchEnabled={onTap !== undefined}
    >
      {piled ? (
        <Pouch
          key="under"
          position="absolute"
          left={-3}
          top={-5}
          {...POUCH}
          rotation={0.035 + 0.03 * jitter(SERIES.indexOf(series), 13)}
          color={series.color}
          colorEnd={series.colorEnd}
          accent={series.accent}
          print={POUCH_PRINTS[series.print]}
          seed={SERIES.indexOf(series) * VOLUME_SEEDS + 5}
        />
      ) : undefined}
      <OpticalView {...POUCH} {...pose} ignoreParentViewport touchEnabled={false}>
        <OpticalView
          key="shadow"
          position="absolute"
          left={8}
          top={34}
          width={POUCH.width - 16}
          height={POUCH.height - 44}
          borderRadius={10}
          backgroundColor={series.colorEnd}
          hasShadow
          shadowBlur={16 + lift * 40}
          shadowOffsetY={9 + lift * 16}
          shadowColor="rgba(0, 0, 0, 0.55)"
        />
        <Pouch
          key="film"
          position="absolute"
          left={0}
          top={0}
          {...POUCH}
          color={series.color}
          colorEnd={series.colorEnd}
          accent={series.accent}
          print={POUCH_PRINTS[series.print]}
          torn={torn}
          seed={SERIES.indexOf(series) * VOLUME_SEEDS + volume}
        />
        <Sticker key="hero" name={series.heroes[volume]} place={HERO} />
        <OpticalView key="plate" position="absolute" left={14} top={204} width={POUCH.width - 28} height={48} borderRadius={12} backgroundColor="#ffffff">
          <layout width="100%" height="100%" flexDirection="row" alignItems="center" padding={12}>
            <layout flexGrow={1}>
              <label value={series.title} font={systemBoldFont(27)} color={INK} />
            </layout>
            <label value={`第 ${volume + 1} 弹`} font={systemBoldFont(14)} color={withAlpha(INK, 0.62)} />
          </layout>
        </OpticalView>
      </OpticalView>
    </view>;
  }
}

/** No two packs are creased alike. */
const VOLUME_SEEDS = 7;
