import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { MARGIN } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { AcrylicSlab } from '../wall/AcrylicSlab';
import { WallBackdrop } from '../wall/WallBackdrop';
import { clinging, sizeAt } from '../wall/WallGeometry';
import { SitePreview } from './SitePreview';
import { siteAt, VERSIONS } from './Sites';

interface TimeState {
  /** The version in front; those before it have been taken off. */
  at: number;
  pull: number;
  kept: number;
}

/** How many of the stack are seen at a time. Each lies over the next, and a glass over another needs a picture of what is behind it. */
const SEEN = 4;
/** A drag this long goes one version back. */
const REACH = 90;
const WIDTH = 196;
const HEIGHT = 272;
const BAR = 64;

/** Every version of a site, one slab behind another: pulling the front ones aside goes back in time. */
export class TimePlay extends LiquidPlay<TimeState> {
  state: TimeState = { at: 0, pull: 0, kept: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.settle,
    onMove: ({ deltaX }) => this.put({ pull: -deltaX / REACH }),
    onEnd: ({ flickX }) => {
      const now = this.now;
      this.put({ at: now, pull: 0 });
      this.flow({ at: clamp(Math.round(now - flickX / REACH), 0, VERSIONS.length - 1) });
    },
  });
  private get now(): number {
    return clamp(this.state.at + this.state.pull, -0.3, VERSIONS.length - 0.7);
  }
  private keep = (): void => this.setState({ kept: clamp(Math.round(this.now), 0, VERSIONS.length - 1) });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const at = clinging(this.now);
    const left = (stage.width - WIDTH) / 2 - 34;
    const top = stage.top + (stage.height - stage.top - HEIGHT - BAR) / 2 + 34;
    <view position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <WallBackdrop key="backdrop" width={stage.width} height={stage.height} />
      {VERSIONS.forEach((version, i) => {
        const behind = i - at;
        const gone = clamp(-behind, 0, 1);
        const away = Math.max(0, behind);
        if (away >= SEEN) {
          return;
        }
        const site = siteAt(version.site);
        <AcrylicSlab
          key={`version-${i}`}
          zIndex={VERSIONS.length - i}
          rect={{ left: left + away * 40 - gone * (left + WIDTH + 60), top: top - away * 34, width: WIDTH, height: HEIGHT }}
          scale={sizeAt(away * 120)}
          opacity={clamp(SEEN - away, 0, 1)}
          pose={{ tiltX: 0, tiltY: 20 + 16 * Math.min(1, away) + gone * 30 }}
          thickness={14}
          borderRadius={18}
          glow={site.from}
          accessibilityLabel={version.label}
          print={(w, h) => {
            <SitePreview site={site} width={w} height={h} parts={version.parts} />;
          }}
        />;
      })}
    </view>;
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    const at = clamp(Math.round(this.now), 0, VERSIONS.length - 1);
    const kept = at === this.state.kept;
    const top = stage.height - Math.max(24, stage.bottomInset) - BAR;
    const { label, when } = VERSIONS[at];
    this.renderDrop('what', { left: MARGIN, top, width: stage.width - MARGIN * 2 - 128, height: 52 }, { label: `${label} · ${when.split(' · ')[1]}`, fontSize: 14 });
    this.renderDrop('keep', { left: stage.width - MARGIN - 122, top, width: 122, height: 52 }, {
      role: 'handled',
      label: kept ? '正在用这版' : '回到这一版',
      color: kept ? palette.dimInk : palette.mark,
      onTap: this.keep,
    });
  }
}
