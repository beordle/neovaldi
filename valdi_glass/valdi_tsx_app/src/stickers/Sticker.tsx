import { PuffySticker } from 'glass_kit/src/GlassEffects.generated';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { FLAT, Pose } from '../wall/WallGeometry';
import { STICKER, StickerPlace } from './StickerGeometry';
import { StickerName } from './Stickers';
import { STICKER_PICTURES } from './stickerPictures';

export interface StickerViewModel {
  name: StickerName;
  place: StickerPlace;
  pose?: Pose;
  /** How far it is off what it lies on, from 0 to 1. */
  lift?: number;
  /** How much of it is peeled off, from 0 to 1, and from which side, in radians. */
  fold?: number;
  foldAngle?: number;
  /** A light that runs over it once, from 0 to 1. */
  gleam?: number;
  /** Only the hollow it is pressed out of. */
  hollow?: boolean;
  opacity?: number;
  zIndex?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
}

/** A puffy sticker lying somewhere, or the hollow it left. */
export class Sticker extends Component<StickerViewModel> {
  onRender(): void {
    const { name, place, pose = FLAT, lift = 0, fold = 0, foldAngle = 0, gleam = 0, hollow = false, opacity = 1, zIndex, accessibilityLabel, onTap } = this.viewModel;
    const { art, relief } = STICKER_PICTURES[name];
    <view
      position="absolute"
      left={place.x - STICKER / 2}
      top={place.y - STICKER / 2}
      width={STICKER}
      height={STICKER}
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
      <OpticalView width={STICKER} height={STICKER} {...pose} ignoreParentViewport touchEnabled={false}>
        <PuffySticker
          width={STICKER}
          height={STICKER}
          image={art}
          image2={relief}
          lift={lift}
          fold={fold}
          foldAngle={foldAngle}
          gleam={gleam}
          hollow={hollow ? 1 : 0}
        />
      </OpticalView>
    </view>;
  }
}
