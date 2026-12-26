import { withAlpha } from 'glass_kit/src/GlassColor';
import { Foil } from 'glass_kit/src/GlassFoil';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { FLAT, Pose } from '../wall/WallGeometry';
import { CardPlace } from './CardGeometry';
import { Card, CARD, CARDS } from './Cards';

export interface FoilCardViewModel {
  card: Card;
  place: CardPlace;
  /** How it is held: its foil shines by it. */
  pose?: Pose;
  /** Its back is seen instead. */
  faceDown?: boolean;
  /** Others lie on it, and no more than its edges show: it goes without its foil. */
  covered?: boolean;
  /** How far it is off the table, from 0 to 1. */
  lift?: number;
  zIndex?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
}

const RIM = 9;
const CORNER = 18;
const INSIDE = { width: CARD.width - RIM * 2, height: CARD.height - RIM * 2 };

/** A card in a metal frame under a foil. It is one plane, and is drawn at any size as it is at its own. */
export class FoilCard extends Component<FoilCardViewModel> {
  onRender(): void {
    const { card, place, pose = FLAT, faceDown = false, covered = false, lift = 0, zIndex, onTap } = this.viewModel;
    <view
      position="absolute"
      left={place.x - CARD.width / 2}
      top={place.y - CARD.height / 2}
      {...CARD}
      rotation={place.rotation}
      scaleX={place.scale}
      scaleY={place.scale}
      zIndex={zIndex}
      ignoreParentViewport
      accessibilityLabel={this.viewModel.accessibilityLabel}
      onTap={onTap}
    >
      <OpticalView
        {...CARD}
        {...pose}
        borderRadius={CORNER}
        backgroundColor={faceDown ? '#4b3a86' : card.metal[0]}
        backgroundColorEnd={faceDown ? '#120d26' : card.metal[1]}
        gradAngle={135}
        hasShadow
        shadowBlur={14 + lift * 40}
        shadowOffsetY={6 + lift * 10}
        shadowColor={lift > 0 ? withAlpha(card.light, 0.25 + lift * 0.25) : 'rgba(0, 0, 0, 0.45)'}
        touchEnabled={false}
      >
        {covered ? undefined : faceDown ? this.renderBack() : this.renderFace(card, place.scale)}
      </OpticalView>
    </view>;
  }

  private renderFace(card: Card, scale: number): void {
    <image key="picture" src={card.picture} position="absolute" left={RIM} top={RIM} {...INSIDE} borderRadius={CORNER - RIM} objectFit="cover" />;
    <OpticalView
      key="shade"
      position="absolute"
      left={RIM}
      top={CARD.height - RIM - 96}
      width={INSIDE.width}
      height={96}
      borderRadius={CORNER - RIM}
      backgroundColor="rgba(8, 6, 14, 0)"
      backgroundColorEnd="rgba(8, 6, 14, 0.78)"
    />;
    <Foil
      key="foil"
      position="absolute"
      left={0}
      top={0}
      {...CARD}
      borderRadius={CORNER}
      foilPattern={card.pattern}
      // A foil is grained in points of the screen, and this one grows with its card.
      foilGrain={(card.grain ?? 1) * scale}
      foilStrength={card.strength}
      foilTint={card.tint}
      foilSeed={CARDS.indexOf(card) + 1}
    />;
    <layout key="name" position="absolute" left={RIM + 14} right={RIM + 14} bottom={RIM + 12} flexDirection="row" alignItems="flex-end">
      <layout flexGrow={1}>
        <label value={card.name} font={systemBoldFont(25)} color="#ffffff" />
      </layout>
      <label value={`${card.finish}  ${CARDS.indexOf(card) + 1}/${CARDS.length}`} font={systemFont(12)} color="rgba(255, 255, 255, 0.86)" marginBottom={5} />
    </layout>;
  }

  private renderBack(): void {
    <Foil key="back" position="absolute" left={0} top={0} {...CARD} borderRadius={CORNER} foilPattern="rings" foilStrength={0.42} />;
    <view
      key="line"
      position="absolute"
      left={RIM}
      top={RIM}
      {...INSIDE}
      borderRadius={CORNER - RIM}
      borderWidth={1.5}
      borderColor="rgba(255, 255, 255, 0.4)"
      justifyContent="center"
      alignItems="center"
    >
      <label value="八景" font={systemBoldFont(34)} color="rgba(255, 255, 255, 0.92)" />
    </view>;
  }
}
