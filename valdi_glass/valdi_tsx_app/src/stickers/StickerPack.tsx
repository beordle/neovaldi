import { withAlpha } from 'glass_kit/src/GlassColor';
import { Pouch } from 'glass_kit/src/GlassEffects.generated';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { FLAT, Pose } from '../wall/WallGeometry';
import { Sticker } from './Sticker';
import { POUCH, StickerPlace } from './StickerGeometry';
import { POUCH_PRINTS, Series, SERIES } from './Stickers';

export interface StickerPackViewModel {
  series: Series;
  volume: number;
  place: StickerPlace;
  pose?: Pose;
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

/** A blown-up pack of stickers, drawn at any size as it is at its own. */
export class StickerPack extends Component<StickerPackViewModel> {
  onRender(): void {
    const { series, volume, place, pose = FLAT, torn = 0, lift = 0, opacity = 1, zIndex, accessibilityLabel, onTap } = this.viewModel;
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
