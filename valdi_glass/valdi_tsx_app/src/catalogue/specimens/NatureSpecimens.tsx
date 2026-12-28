import { DragGesture } from 'glass_kit/src/GlassDrag';
import { CardPack, Dissolve, FluidGradient, HoloCard, LightBurst, Pouch, PuffySticker } from 'glass_kit/src/GlassEffects.generated';
import { Foil } from 'glass_kit/src/GlassFoil';
import { FoilPattern } from 'glass_kit/src/GlassFoilPattern';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Aurora, IceSheet, LightBeam, LiquidGlass, OpticalImage, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { InkTodo, TODO_HEIGHT } from '../../materials/MaterialControls';
import { MaterialPiece } from '../../materials/MaterialPiece';
import { CARD, MATERIALS } from '../../materials/Materials';
import { Turn } from '../../treasures/TreasureGeometry';
import { SIZES, Treasure } from '../../treasures/Treasures';
import { TreasureView } from '../../treasures/TreasureView';
import { SITES } from '../../sites/Sites';
import { STICKER_PICTURES } from '../../stickers/stickerPictures';
import { CARD_PICTURES } from '../../packs/cardPictures';
import { SAMPLE_PICTURES } from '../../theme/samplePictures';

export const ICE_SHEET_SPECIMEN_HEIGHT = 150;
export const AURORA_SPECIMEN_HEIGHT = 170;
export const FLUID_GRADIENT_SPECIMEN_HEIGHT = 170;
export const DISSOLVE_SPECIMEN_HEIGHT = 170;
export const OPTICAL_IMAGE_SPECIMEN_HEIGHT = 170;
export const HOLO_CARD_SPECIMEN_HEIGHT = 224;
export const CARD_PACK_SPECIMEN_HEIGHT = 260;
export const LIGHT_BURST_SPECIMEN_HEIGHT = 220;
export const LIGHT_BEAM_SPECIMEN_HEIGHT = 120;
export const FOIL_SPECIMEN_HEIGHT = 190;
export const PUFFY_STICKER_SPECIMEN_HEIGHT = 170;
export const POUCH_SPECIMEN_HEIGHT = 200;

const FOILS: readonly FoilPattern[] = ['rainbow', 'cloud', 'shatter', 'glitter', 'rings', 'prism', 'film', 'brushed'];
const FOIL_GRAINS: { [pattern in FoilPattern]?: number } = { cloud: 60, shatter: 20, glitter: 7, prism: 14, film: 80, brushed: 4 };

/** The eight foils on dark tiles, which lean to a finger that goes over them. */
export class FoilSpecimen extends StatefulComponent<{}, { tiltY: number }> {
  state = { tiltY: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.bouncy,
    onMove: ({ deltaX }) => this.setState({ tiltY: Math.max(-40, Math.min(40, deltaX / 3)) }),
    onEnd: () => this.setState({ tiltY: 0 }),
  });

  onRender(): void {
    <view width="100%" height={FOIL_SPECIMEN_HEIGHT} flexDirection="row" flexWrap="wrap" justifyContent="center" alignItems="center" {...this.drag.handlers}>
      {FOILS.forEach(pattern => {
        <OpticalView key={pattern} width={66} height={86} margin={4} borderRadius={12} backgroundColor="#2a2440" backgroundColorEnd="#0d0b16" tiltY={this.state.tiltY}>
          <Foil width="100%" height="100%" borderRadius={12} foilPattern={pattern} foilGrain={FOIL_GRAINS[pattern]} />
        </OpticalView>;
      })}
    </view>;
  }
}

/** A sticker whose edge comes up as a finger pulls at it. */
export class PuffyStickerSpecimen extends StatefulComponent<{}, { fold: number; foldAngle: number }> {
  state = { fold: 0.2, foldAngle: -0.7 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.bouncy,
    onMove: ({ deltaX, deltaY }) =>
      this.setState({ fold: Math.min(0.8, Math.hypot(deltaX, deltaY) / 150), foldAngle: Math.atan2(-deltaY, -deltaX) }),
    onEnd: () => this.setState({ fold: 0 }),
  });

  onRender(): void {
    const { art, relief } = STICKER_PICTURES.flower;
    <view width="100%" height={PUFFY_STICKER_SPECIMEN_HEIGHT} justifyContent="center" alignItems="center" {...this.drag.handlers}>
      <PuffySticker width={150} height={150} image={art} image2={relief} {...this.state} />
    </view>;
  }
}

/** A pack that tears open and closes again at a tap. */
export class PouchSpecimen extends StatefulComponent<{}, { torn: number }> {
  state = { torn: 0 };

  private onTap = (): void => {
    this.animate(GlassMotion.settle, () => this.setState({ torn: this.state.torn < 0.5 ? 1 : 0 }));
  };

  onRender(): void {
    <view width="100%" height={POUCH_SPECIMEN_HEIGHT} justifyContent="center" alignItems="center" accessibilityLabel="撕开或合上" onTap={this.onTap}>
      <Pouch width={120} height={180} torn={this.state.torn} image={SITES[3].picture} />
    </view>;
  }
}

export const MATERIAL_SPECIMEN_HEIGHT = 216;
const KINDS = Object.values(MATERIALS);
const LAMP = { x: -0.1, y: 0 };
/** What is on this page is laid out by its middle, under a lamp that stays where it is. */
class OnTable extends Component {
  onRender(): void {
    <view width="100%" height={MATERIAL_SPECIMEN_HEIGHT} justifyContent="center" alignItems="center" borderRadius={20} backgroundColor="#CFCAC3">
      <layout {...CARD}>
        <slot />
      </layout>
    </view>;
  }
}

/** A card that is of the next material at every tap. */
export class MaterialSpecimen extends StatefulComponent<{}, { shown: number }> {
  state = { shown: 1 };

  private onTap = (): void => this.setState({ shown: (this.state.shown + 1) % KINDS.length });

  onRender(): void {
    const { kind, name, card, mark, ...look } = KINDS[this.state.shown];
    <OnTable>
      <view {...CARD} accessibilityLabel={`${name}，换一种材质`} onTap={this.onTap}>
        <MaterialPiece {...CARD} kind={kind} color={card} image={mark} marked={look.marked} radius={look.radius} edge={look.edge} stitched={look.stitched} lift={8} lamp={LAMP} />
      </view>
    </OnTable>;
  }
}

export class InkSpecimen extends Component {
  onRender(): void {
    const { cotton } = MATERIALS;
    <OnTable>
      <MaterialPiece {...CARD} kind="cotton" color={cotton.card} radius={cotton.radius} edge={cotton.edge} lift={8} lamp={LAMP} />
      <InkTodo text="点一下，划掉它" left={24} top={(CARD.height - TODO_HEIGHT) / 2} width={CARD.width - 48} lamp={LAMP} />
    </OnTable>;
  }
}

export const TREASURE_SPECIMEN_HEIGHT = 230;

/** A treasure that turns over at a tap. */
export class TreasureSpecimen extends StatefulComponent<{ treasure: Treasure; rank: number }, { turn: Turn }> {
  state = { turn: { x: 8, y: -24 } };

  private onTap = (): void => {
    this.animate(GlassMotion.bouncy, () => this.setState({ turn: { x: 8, y: this.state.turn.y + 180 } }));
  };

  onRender(): void {
    const { treasure, rank } = this.viewModel;
    const { width, height } = SIZES[treasure.kind];
    const scale = 220 / height;
    <view width="100%" height={TREASURE_SPECIMEN_HEIGHT} justifyContent="center" alignItems="center" accessibilityLabel="翻面" onTap={this.onTap}>
      <layout width={width * scale} height={height * scale}>
        <TreasureView treasure={treasure} rank={rank} turn={this.state.turn} place={{ x: (width * scale) / 2, y: (height * scale) / 2, scale }} />
      </layout>
    </view>;
  }
}

export class IceSheetSpecimen extends Component {
  onRender(): void {
    // Over a part of the wallpaper, so it lies on it and is not of it.
    <IceSheet compositorLayer="content" width="100%" height={ICE_SHEET_SPECIMEN_HEIGHT} borderRadius={24} />;
  }
}

export class AuroraSpecimen extends Component {
  onRender(): void {
    <OpticalView
      width="100%"
      height={AURORA_SPECIMEN_HEIGHT}
      borderRadius={24}
      clipToBounds={true}
      slowClipping={true}
      backgroundColor="#050A1C"
      backgroundColorEnd="#0B2A3A"
      gradAngle={180}
    >
      <Aurora width="100%" height="100%" auroraEnergy={0.6} />
    </OpticalView>;
  }
}

export class FluidGradientSpecimen extends Component {
  onRender(): void {
    // Standing still, so that a list of specimens asks for no frames.
    <FluidGradient width="100%" height={FLUID_GRADIENT_SPECIMEN_HEIGHT} borderRadius={24} justifyContent="center" alignItems="center" speed={0}>
      <LiquidGlass width={96} height={96} borderRadius={48} glassMode="lens" glassBlurRadius={0} />
    </FluidGradient>;
  }
}

export class DissolveSpecimen extends Component {
  onRender(): void {
    <Dissolve
      width="100%"
      height={DISSOLVE_SPECIMEN_HEIGHT}
      borderRadius={24}
      image={SAMPLE_PICTURES[0].url}
      image2={SAMPLE_PICTURES[1].url}
      progress={0.5}
    />;
  }
}

export class OpticalImageSpecimen extends Component {
  onRender(): void {
    <OpticalImage
      width="100%"
      height={OPTICAL_IMAGE_SPECIMEN_HEIGHT}
      borderRadius={24}
      src={SAMPLE_PICTURES[0].url}
      objectFit="cover"
      imageFilter="duotone"
      imageGrain={true}
    />;
  }
}

export class HoloCardSpecimen extends Component {
  onRender(): void {
    <view width="100%" height={HOLO_CARD_SPECIMEN_HEIGHT} flexDirection="row" justifyContent="center" alignItems="center">
      <HoloCard width={150} height={210} borderRadius={8} marginRight={14} image={CARD_PICTURES.cosmosRare} finish="galaxy" shine={1} />
      <HoloCard width={150} height={210} borderRadius={8} image={CARD_PICTURES.stormRare} finish="shatter" shine={1} />
    </view>;
  }
}

export class CardPackSpecimen extends Component {
  onRender(): void {
    <view width="100%" height={CARD_PACK_SPECIMEN_HEIGHT} alignItems="center">
      <CardPack width={173} height={CARD_PACK_SPECIMEN_HEIGHT} image={CARD_PICTURES.emberPack} opening="tear" progress={0.4} room={1.3} />
    </view>;
  }
}

export class LightBurstSpecimen extends Component {
  onRender(): void {
    // Standing still, so that a list of specimens asks for no frames.
    <OpticalView width="100%" height={LIGHT_BURST_SPECIMEN_HEIGHT} borderRadius={24} backgroundColor="#0d0b1f" alignItems="center">
      <LightBurst width={LIGHT_BURST_SPECIMEN_HEIGHT} height={LIGHT_BURST_SPECIMEN_HEIGHT} speed={0} time={2} />
    </OpticalView>;
  }
}

export class LightBeamSpecimen extends Component {
  onRender(): void {
    <view width="100%" height={LIGHT_BEAM_SPECIMEN_HEIGHT} justifyContent="center" alignItems="center">
      <LiquidGlass width={96} height={96} borderRadius={48} />
      <LightBeam
        position="absolute"
        left={6}
        top={22}
        width={2}
        height={2}
        lightAngle={8}
        lightRays={2}
        lightAperture={4}
        lightBands={16}
        lightDispersion={0.05}
        lightPower={5}
        lightReach={420}
      />
    </view>;
  }
}
