import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

const { height, radius, spacing, type } = GLASS_METRICS;

const CAROUSEL_SLIDES: Array<{ title: string; sub: string; badge: string }> = [
  { title: 'Tahoe 26 · 光线折射内核', sub: 'WGSL SSOT · 4-Mip 共享模糊金字塔', badge: 'OPTICS' },
  { title: 'AppleSpring · 3 区间解析弹簧', sub: 'C++ VSync 零跨线程抖动 · 速度耦合挤压', badge: 'SPRING' },
  { title: 'Vulkan 1.1 · TBDR 零降级', sub: '4 块脏矩形裁剪 · 骁龙 660 满帧稳跑', badge: 'ENGINE' },
];

/** A release turns the page once the finger has travelled or is moving at least this much. */
const PAGE_TURN_DISTANCE = 36;
const PAGE_TURN_VELOCITY = 220;
/** The card follows the finger by this fraction, up to the limit. */
const DRAG_FOLLOW = 0.35;
const MAX_DRAG_OFFSET = 48;

interface CarouselState {
  carouselPage: number;
  carouselDragX: number; // offset of the card under the finger
}

/** Paged carousel card, tinted with the accent, with a page control: swipe it, or use the dots and the buttons. */
export class CarouselExhibit extends Exhibit<ExhibitViewModel, CarouselState> {
  state: CarouselState = { carouselPage: 0, carouselDragX: 0 };

  private readonly dotHandlers = CAROUSEL_SLIDES.map((_, index) => () => this.showPage(index));

  protected memoryKey(): string {
    return 'carousel';
  }

  protected restingState(): Partial<CarouselState> {
    return { carouselDragX: 0 };
  }

  private showPage(page: number): void {
    this.animateSpring({ carouselPage: page, carouselDragX: 0 });
  }

  private onDrag = (e: TouchPointEvent): void => {
    const dx = e.deltaX ?? 0;
    if (e.state === DRAG_ENDED) {
      let nextPage = this.state.carouselPage;
      const vx = e.velocityX ?? 0;
      if ((dx < -PAGE_TURN_DISTANCE || vx < -PAGE_TURN_VELOCITY) && nextPage < CAROUSEL_SLIDES.length - 1) {
        nextPage += 1;
      } else if ((dx > PAGE_TURN_DISTANCE || vx > PAGE_TURN_VELOCITY) && nextPage > 0) {
        nextPage -= 1;
      }
      this.showPage(nextPage);
      return;
    }
    // Not animated: the card tracks the finger.
    this.setState({ carouselDragX: Math.max(-MAX_DRAG_OFFSET, Math.min(MAX_DRAG_OFFSET, dx * DRAG_FOLLOW)) });
  };

  private onPreviousPage = (): void => {
    this.showPage((this.state.carouselPage + CAROUSEL_SLIDES.length - 1) % CAROUSEL_SLIDES.length);
  };

  private onNextPage = (): void => {
    this.showPage((this.state.carouselPage + 1) % CAROUSEL_SLIDES.length);
  };

  onRender(): void {
    const { carouselPage, carouselDragX } = this.state;
    const { activeMaterial, cardBlur } = this.opticsSource.resolve();
    const { accentTint, onAccent } = this.themeSource.resolve();
    // What sits on the accent-tinted card is drawn in the accent's own content colour, fainter for a fill.
    const onAccentFill = withAlpha(onAccent, 0.2);
    const slide = CAROUSEL_SLIDES[carouselPage];
    <LiquidGlass
      width="100%"
      height={154}
      borderRadius={radius.card}
      glassBlurRadius={cardBlur}
      glassTint={accentTint}
      bevelWidth={20}
      refractStrength={18}
      rimIntensity={1.15}
      glassMaterial={activeMaterial}
      flexDirection="column"
      justifyContent="space-between"
      padding={spacing.cardPadding}
      translationX={carouselDragX}
      onDrag={this.onDrag}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24}>
        <view width={66} height={22} borderRadius={pillRadius(22)} backgroundColor={onAccentFill} justifyContent="center" alignItems="center">
          <label {...type.captionStrong} value={slide.badge} textAlign="center" color={onAccent} width={58} />
        </view>
        <label {...type.caption} value={`PageTabViewStyle · ${carouselPage + 1} / ${CAROUSEL_SLIDES.length}`} textAlign="right" color={onAccent} width={150} />
      </view>
      <view flexDirection="column" height={50} justifyContent="center">
        <label {...type.headline} value={slide.title} color={onAccent} marginBottom={4} />
        <label {...type.label} value={slide.sub} color={onAccent} />
      </view>
      {/* Page control dots between the previous and next buttons */}
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={height.pill}>
        <GlassPillButton label="上页" icon="chevronLeft" fillColor={onAccentFill} contentColor={onAccent} onTap={this.onPreviousPage} />
        <view flexDirection="row" alignItems="center" height={16}>
          {CAROUSEL_SLIDES.forEach((_, pi) => {
            <OpticalView
              width={carouselPage === pi ? 28 : 8}
              height={8}
              borderRadius={4}
              marginRight={pi < CAROUSEL_SLIDES.length - 1 ? 6 : 0}
              backgroundColor={carouselPage === pi ? onAccent : withAlpha(onAccent, 0.4)}
              onTap={this.dotHandlers[pi]}
            />;
          })}
        </view>
        <GlassPillButton label="下页" trailingIcon="chevronRight" fillColor={onAccentFill} contentColor={onAccent} onTap={this.onNextPage} />
      </view>
    </LiquidGlass>;
  }
}
