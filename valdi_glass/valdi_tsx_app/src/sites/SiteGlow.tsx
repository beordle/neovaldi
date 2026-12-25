import { mixColors } from 'glass_kit/src/GlassColor';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';

export interface SiteGlowViewModel {
  /** Two colours as `#rrggbb`: the light the wall is in. */
  light: string;
  tint: string;
}

const NIGHT = '#07070c';

/** A dark room, lit from behind the wall by the site that is looked at. */
export class SiteGlow extends Component<SiteGlowViewModel> {
  onRender(): void {
    const { light, tint } = this.viewModel;
    const lit = (color: string, amount: number): number => parseInt(mixColors(NIGHT, color, amount).slice(1, 7), 16);
    <MeshGradient
      compositorLayer="background"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      meshColors={[lit(tint, 0.1), lit(tint, 0.3), lit(tint, 0.12), lit(light, 0.2), lit(light, 0.5), lit(tint, 0.34), lit(tint, 0.1), lit(light, 0.2), lit(tint, 0.14)]}
    />;
  }
}
