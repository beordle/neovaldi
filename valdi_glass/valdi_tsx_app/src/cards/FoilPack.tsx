import { Foil } from 'glass_kit/src/GlassFoil';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Point } from '../liquid/LiquidGeometry';
import { Pose } from '../wall/WallGeometry';
import { tornStrip } from './CardGeometry';

export interface FoilPackViewModel {
  middle: Point;
  scale: number;
  pose: Pose;
  /** How much of the seal is torn, from 0 to 1. */
  torn: number;
  /** The seal has come off, and the pack drops away from what was in it. */
  open: boolean;
  /** How far down it drops. */
  drop: number;
  /** What is written at its foot. */
  note: string;
  foilSeed: number;
}

/** A pack at its own size, in points: a little wider than a card. */
export const PACK = { width: 258, height: 392 };
const SEAL = 38;
const RIDGES = 32;

/** A sealed pack of foil, whose upper edge tears off from the left. */
export class FoilPack extends Component<FoilPackViewModel> {
  onRender(): void {
    const { middle, scale, pose, torn, open, drop } = this.viewModel;
    const off = PACK.width * torn;
    const bent = tornStrip(off, PACK.width);
    <view
      position="absolute"
      left={middle.x - PACK.width / 2}
      top={middle.y - PACK.height / 2}
      {...PACK}
      scaleX={scale}
      scaleY={scale}
      touchEnabled={false}
      ignoreParentViewport
    >
      <view key="body" position="absolute" left={0} top={0} {...PACK} translationY={open ? drop : 0} rotation={open ? 0.12 : 0} ignoreParentViewport>
        <OpticalView {...PACK} {...pose} ignoreParentViewport>
          {this.renderBody()}
          {torn < 1 ? (
            <layout key="held" position="absolute" left={0} top={0} {...PACK}>
              {this.renderSeal(off, PACK.width - off)}
            </layout>
          ) : undefined}
          <OpticalView
            key="light"
            position="absolute"
            left={0}
            top={SEAL - 2}
            width={Math.max(1, off)}
            height={3}
            borderRadius={1.5}
            backgroundColor="#ffffff"
            hasShadow
            shadowBlur={34}
            shadowOffsetY={0}
            shadowColor="rgba(196, 214, 255, 0.95)"
            opacity={open ? 0 : Math.min(1, torn * 5)}
          />
        </OpticalView>
      </view>
      {/* What has come off turns up around the place it is torn at, and flies off with the last of it. */}
      <view
        key="off"
        position="absolute"
        left={0}
        top={0}
        width={Math.max(1, off)}
        height={SEAL}
        rotation={open ? -1.1 : bent.rotation}
        translationX={open ? 150 : bent.dx}
        translationY={open ? -drop : bent.dy}
        ignoreParentViewport
      >
        {torn > 0.005 ? this.renderSeal(0, off, true) : undefined}
      </view>
    </view>;
  }

  private renderBody(): void {
    const { note, foilSeed, scale } = this.viewModel;
    const height = PACK.height - SEAL;
    <OpticalView
      key="foil"
      position="absolute"
      left={0}
      top={SEAL}
      width={PACK.width}
      height={height}
      backgroundColor="#5b3fd6"
      backgroundColorEnd="#0c0a22"
      gradAngle={155}
      borderRadius={4}
      hasShadow
      shadowBlur={26}
      shadowOffsetY={14}
      shadowColor="rgba(0, 0, 0, 0.55)"
    >
      <Foil key="clouds" position="absolute" left={0} top={0} width={PACK.width} height={height} foilPattern="cloud" foilGrain={96 * scale} foilStrength={0.85} foilSeed={foilSeed} />
      <layout key="words" position="absolute" left={0} top={0} width={PACK.width} height={height - 30} justifyContent="center" alignItems="center">
        <label value="八景" font={systemBoldFont(66)} color="#ffffff" />
        <label value="炫光卡包" font={systemBoldFont(19)} color="rgba(255, 255, 255, 0.92)" marginTop={2} />
        <label value={note} font={systemFont(13)} color="rgba(255, 255, 255, 0.8)" marginTop={10} />
      </layout>
      {this.renderRidges(0, PACK.width, height - 24, 24)}
    </OpticalView>;
  }

  /** The seal from `left` on, `width` of it. The part that has come off starts where it is drawn. */
  private renderSeal(left: number, width: number, loose = false): void {
    <OpticalView
      key="seal"
      position="absolute"
      left={left}
      top={0}
      width={width}
      height={SEAL}
      backgroundColor="#8d78f0"
      backgroundColorEnd="#3a2a9a"
      hasShadow={loose}
      shadowBlur={14}
      shadowOffsetY={8}
      shadowColor="rgba(0, 0, 0, 0.4)"
    >
      <Foil key="shine" position="absolute" left={0} top={0} width={width} height={SEAL} foilPattern="rainbow" foilStrength={0.7} />
      {this.renderRidges(left, width, 0, SEAL)}
    </OpticalView>;
  }

  /** The ridges the foil is pressed together with: those of the whole width that lie in the part from `left` on. */
  private renderRidges(left: number, width: number, top: number, height: number): void {
    const step = PACK.width / RIDGES;
    for (let i = 0; i < RIDGES; i++) {
      const x = (i + 0.5) * step - left;
      if (x > 0 && x < width - 1.5) {
        <view key={`ridge-${i}`} position="absolute" left={x} top={top} width={1.5} height={height} backgroundColor="rgba(255, 255, 255, 0.22)" />;
      }
    }
  }
}
