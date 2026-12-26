import { Dissolve, FluidGradient } from 'glass_kit/src/GlassEffects.generated';
import { Aurora, IceSheet, LightBeam, LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { SAMPLE_PICTURES } from '../../theme/samplePictures';

export const ICE_SHEET_SPECIMEN_HEIGHT = 150;
export const AURORA_SPECIMEN_HEIGHT = 170;
export const FLUID_GRADIENT_SPECIMEN_HEIGHT = 170;
export const DISSOLVE_SPECIMEN_HEIGHT = 170;
export const LIGHT_BEAM_SPECIMEN_HEIGHT = 120;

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
