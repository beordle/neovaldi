import { OpticalView } from 'glass_kit/src/GlassSurface';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { Site } from './Sites';

export interface SitePreviewViewModel {
  site: Site;
  width: number;
  height: number;
  /** How much of the page is there: its bar, its opening picture, its title, its goods, its foot. All of it unless given. */
  parts?: number;
}

/**
 * A site in small, drawn and not a picture of one, so that it is as sharp at any size and angle. It is
 * printed on something clear: the page is a trace of its colour and the rest lets light through.
 */
export class SitePreview extends Component<SitePreviewViewModel> {
  onRender(): void {
    const { site, width, height, parts = 5 } = this.viewModel;
    const u = width / 150;
    const pad = 9 * u;
    const hero = height * 0.46;
    const top = 24 * u;
    const goods = (width - pad * 2 - 12 * u) / 3;
    <view width={width} height={height} backgroundColor={withAlpha(site.page, 0.14)} touchEnabled={false}>
      <label position="absolute" left={pad} top={6 * u} value={site.name} font={systemBoldFont(9.5 * u)} color="#ffffff" />
      <view position="absolute" right={pad} top={10 * u} width={20 * u} height={4 * u} borderRadius={2 * u} backgroundColor="#ffffff" opacity={0.6} />
      {parts > 1 ? (
        <OpticalView
          key="hero"
          position="absolute"
          left={0}
          top={top}
          width={width}
          height={hero}
          backgroundColor={withAlpha(site.from, 0.62)}
          backgroundColorEnd={withAlpha(site.to, 0.82)}
          gradAngle={125}
        />
      ) : undefined}
      {parts > 2 ? (
        <layout key="title" position="absolute" left={pad} top={top + 12 * u}>
          <label value={site.title} font={systemBoldFont(16 * u)} color="#ffffff" numberOfLines={0} />
          <view marginTop={8 * u} width={42 * u} height={13 * u} borderRadius={6.5 * u} backgroundColor="#ffffff" />
        </layout>
      ) : undefined}
      {parts > 3
        ? [0, 1, 2].forEach(i => {
            <OpticalView
              key={`goods-${i}`}
              position="absolute"
              left={pad + i * (goods + 6 * u)}
              top={top + hero + pad}
              width={goods}
              height={goods * 1.15}
              borderRadius={5 * u}
              backgroundColor={site.from}
              backgroundColorEnd={site.to}
              gradAngle={60 + i * 50}
              opacity={0.62}
            />;
          })
        : undefined}
      {parts > 4 ? (
        <view key="foot" position="absolute" left={0} bottom={0} width={width} height={14 * u} backgroundColor={site.ink} opacity={0.4} />
      ) : undefined}
    </view>;
  }
}
