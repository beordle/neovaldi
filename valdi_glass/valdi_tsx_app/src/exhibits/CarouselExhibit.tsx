import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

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
      borderRadius={26}
      glassBlurRadius={cardBlur}
      glassTint={accentTint}
      bevelWidth={20}
      refractStrength={18}
      rimIntensity={1.15}
      glassMaterial={activeMaterial}
      flexDirection="column"
      justifyContent="space-between"
      padding={16}
      translationX={carouselDragX}
      onDrag={this.onDrag}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24}>
        <view width={66} height={22} borderRadius={11} backgroundColor={onAccentFill} justifyContent="center" alignItems="center">
          <label value={slide.badge} font={systemBoldFont(10)} textAlign="center" color={onAccent} width={58} height={14} />
        </view>
        <label value={`PageTabViewStyle · ${carouselPage + 1} / ${CAROUSEL_SLIDES.length}`} font={systemFont(11)} textAlign="right" color={onAccent} width={150} height={16} />
      </view>
      <view flexDirection="column" height={50} justifyContent="center">
        <label value={slide.title} font={systemBoldFont(17)} color={onAccent} height={24} marginBottom={4} />
        <label value={slide.sub} font={systemFont(12)} color={onAccent} height={18} />
      </view>
      {/* Page control dots between the previous and next buttons */}
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={26}>
        <GlassPressable width={56} height={24} borderRadius={12} backgroundColor={onAccentFill} flexDirection="row" justifyContent="center" alignItems="center" onTap={this.onPreviousPage}>
          <GlassIcon name="chevronLeft" size={11} color={onAccent} marginRight={1} />
          <label value="上页" font={systemBoldFont(11)} color={onAccent} height={15} />
        </GlassPressable>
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
        <GlassPressable width={56} height={24} borderRadius={12} backgroundColor={onAccentFill} flexDirection="row" justifyContent="center" alignItems="center" onTap={this.onNextPage}>
          <label value="下页" font={systemBoldFont(11)} color={onAccent} height={15} />
          <GlassIcon name="chevronRight" size={11} color={onAccent} marginLeft={1} />
        </GlassPressable>
      </view>
    </LiquidGlass>;
  }
}
