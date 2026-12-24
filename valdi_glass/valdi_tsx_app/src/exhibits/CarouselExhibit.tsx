import { GLASS_METRICS, pillRadius, touchExtension } from 'glass_kit/src/GlassMetrics';
import { DragGesture, DragRelease } from 'glass_kit/src/GlassDrag';
import { rubberBand } from 'glass_kit/src/GlassGeometry';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { height, radius, spacing, type } = GLASS_METRICS;

/** Height of a slide: its badge row and its two lines of text. */
const SLIDE_HEIGHT = 82;

const CAROUSEL_SLIDES: Array<{ title: string; sub: string; badge: string }> = [
  { title: 'Tahoe 26 · 光线折射内核', sub: 'WGSL SSOT · 4-Mip 共享模糊金字塔', badge: 'OPTICS' },
  { title: 'AppleSpring · 3 区间解析弹簧', sub: 'C++ VSync 零跨线程抖动 · 速度耦合挤压', badge: 'SPRING' },
  { title: 'Vulkan 1.1 · TBDR 零降级', sub: '4 块脏矩形裁剪 · 骁龙 660 满帧稳跑', badge: 'ENGINE' },
];

/** A release turns the page once the finger has travelled or is moving at least this much. */
const PAGE_TURN_DISTANCE = 36;
const PAGE_TURN_VELOCITY = 220;
/** Past its first and last slide the carousel stretches up to this far. */
const MAX_OVERPULL = 48;

/** Gap between two dots, wide enough to tell a tap on one from a tap on the other. */
const DOT_GAP = 14;

interface CarouselState {
  carouselPage: number;
  carouselDragX: number; // how far the finger has pulled the slides
}

/** Paged carousel card, tinted with the accent, with a page control: swipe it, or use the dots and the buttons. */
export class CarouselExhibit extends Exhibit<ExhibitViewModel, CarouselState> {
  state: CarouselState = { carouselPage: 0, carouselDragX: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    // Either way on every page: past the first or the last the card stretches and springs back.
    axis: 'horizontal',
    onMove: sample => {
      const { carouselPage } = this.state;
      const pastEnd = sample.deltaX > 0 ? carouselPage === 0 : carouselPage === CAROUSEL_SLIDES.length - 1;
      this.setState({ carouselDragX: pastEnd ? rubberBand(sample.deltaX, MAX_OVERPULL) : sample.deltaX });
    },
    onEnd: release => this.onDragEnd(release),
  });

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

  /** Turns the page the way the finger was going, if it went far or fast enough, and lets the card spring back. */
  private onDragEnd(release: DragRelease): void {
    const { deltaX, velocityX } = release;
    let nextPage = this.state.carouselPage;
    if ((deltaX < -PAGE_TURN_DISTANCE || velocityX < -PAGE_TURN_VELOCITY) && nextPage < CAROUSEL_SLIDES.length - 1) {
      nextPage += 1;
    } else if ((deltaX > PAGE_TURN_DISTANCE || velocityX > PAGE_TURN_VELOCITY) && nextPage > 0) {
      nextPage -= 1;
    }
    this.setState({ carouselPage: nextPage, carouselDragX: 0 });
  }

  private onPreviousPage = (): void => {
    this.showPage(Math.max(0, this.state.carouselPage - 1));
  };

  private onNextPage = (): void => {
    this.showPage(Math.min(CAROUSEL_SLIDES.length - 1, this.state.carouselPage + 1));
  };

  onRender(): void {
    const { carouselPage, carouselDragX } = this.state;
    const { activeMaterial, cardBlur, cardMode } = this.opticsSource.resolve();
    // What sits on the accent-tinted card is drawn in that glass's own content colour, on its own recess.
    const { accentTint, onAccentTint: onAccent, accentTintRecess: onAccentFill } = this.themeSource.resolve();
    <LiquidGlass
      width="100%"
      height={154}
      borderRadius={radius.card}
      glassMode={cardMode}
      glassBlurRadius={cardBlur}
      glassTint={accentTint}
      bevelWidth={20}
      refractStrength={18}
      rimIntensity={1.15}
      glassMaterial={activeMaterial}
      flexDirection="column"
      justifyContent="space-between"
      padding={spacing.cardPadding}
      clipToBounds={true}
      {...this.drag.handlers}
    >
      {/* The slides side by side: they follow the finger, and the page turn springs them on. */}
      <view width="100%" height={SLIDE_HEIGHT} translationX={carouselDragX}>
        {CAROUSEL_SLIDES.forEach((slide, index) => {
          <view
            key={slide.badge}
            position="absolute"
            left={`${(index - carouselPage) * 100}%`}
            marginLeft={(index - carouselPage) * spacing.cardPadding * 2}
            top={0}
            width="100%"
            height="100%"
            flexDirection="column"
            justifyContent="space-between"
            accessibilityNavigation={index === carouselPage ? undefined : 'ignored'}
          >
            <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24}>
              <view width={66} height={22} borderRadius={pillRadius(22)} backgroundColor={onAccentFill} justifyContent="center" alignItems="center">
                <label {...type.captionStrong} value={slide.badge} textAlign="center" color={onAccent} width={58} />
              </view>
              <label {...type.caption} value={`PageTabViewStyle · ${index + 1} / ${CAROUSEL_SLIDES.length}`} textAlign="right" color={onAccent} width={150} />
            </view>
            <view flexDirection="column" height={50} justifyContent="center">
              <label {...type.headline} value={slide.title} color={onAccent} marginBottom={4} />
              <label {...type.label} value={slide.sub} color={onAccent} />
            </view>
          </view>;
        })}
      </view>
      {/* Page control dots between the previous and next buttons */}
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={height.pill}>
        <GlassPillButton label="上页" enabled={carouselPage > 0} icon="chevronLeft" fillColor={onAccentFill} contentColor={onAccent} onTap={this.onPreviousPage} />
        <view flexDirection="row" alignItems="center" height={16}>
          {CAROUSEL_SLIDES.forEach((_, pi) => {
            <GlassPressable
              key={`dot-${pi}`}
              accessibilityCategory="radio"
              accessibilityLabel={`第 ${pi + 1} 页`}
              accessibilityStateSelected={carouselPage === pi}
              touchAreaExtensionTop={touchExtension(8)}
              touchAreaExtensionBottom={touchExtension(8)}
              // Halfway to the next dot: any further would reach over it.
              touchAreaExtensionLeft={DOT_GAP / 2}
              touchAreaExtensionRight={DOT_GAP / 2}
              width={carouselPage === pi ? 28 : 8}
              height={8}
              borderRadius={4}
              marginRight={pi < CAROUSEL_SLIDES.length - 1 ? DOT_GAP : 0}
              backgroundColor={carouselPage === pi ? onAccent : onAccentFill}
              onTap={this.dotHandlers[pi]}
            />;
          })}
        </view>
        <GlassPillButton label="下页" enabled={carouselPage < CAROUSEL_SLIDES.length - 1} trailingIcon="chevronRight" fillColor={onAccentFill} contentColor={onAccent} onTap={this.onNextPage} />
      </view>
    </LiquidGlass>;
  }
}
