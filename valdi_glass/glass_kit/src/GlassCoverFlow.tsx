import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemFont, systemMediumFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import type { ScrollView } from 'valdi_tsx/src/NativeTemplateElements';
import type { ScrollDragEndingEvent, ScrollEvent, ScrollOffset } from 'valdi_tsx/src/GestureEvents';
import {
  computeCoverFlowLayout,
  coverFlowCardPose,
  coverFlowMonogram,
  coverFlowNearestIndex,
  coverFlowPaletteFor,
  coverFlowProjectedIndex,
  type GlassCoverFlowItem,
  type GlassCoverFlowPalette,
} from './GlassCoverFlowMath';
import { clamp } from './GlassGeometry';
import { glassReducedMotion } from './GlassReducedMotion';
import { LiquidGlass, MeshGradient, OpticalView, VariableBlur } from './GlassSurface';
import { GlassTheme, darkGlassTheme, lightGlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassCoverFlowViewModel {
  readonly items: readonly GlassCoverFlowItem[];
  /** Viewport width in points used to size cards and center the first/last cover. */
  readonly viewportWidth: number;
  /** Optional controlled active index; when omitted, the component tracks active index internally. */
  readonly activeIndex?: number;
  /** Explicit theme override; otherwise inherits from `GlassThemeProvider` or `dark`. */
  readonly theme?: GlassTheme;
  /** Convenience dark/light toggle when neither `theme` nor `GlassThemeProvider` is supplied. */
  readonly dark?: boolean;
  /** Optional header label rendered above the carousel. */
  readonly sectionTitle?: string;
  /** Whether to show the `N / Total` counter beside `sectionTitle` (default true when sectionTitle is set). */
  readonly showCounter?: boolean;
  /** Whether to render the dynamic 3x3 OKLab MeshGradient ambient aura behind the carousel (default true). */
  readonly showAmbientMesh?: boolean;
  /** Whether to render the progressive VariableBlur caption band on the bottom of each cover (default true). */
  readonly showCaptionScrim?: boolean;
  /** Whether to render the pill page indicator dots under the carousel (default true when items.length > 1). */
  readonly showPageDots?: boolean;
  /** Whether to render a 2-column mini cover shelf below the carousel (default false). */
  readonly showShelfGrid?: boolean;
  /** Heading for the optional mini cover shelf. */
  readonly shelfTitle?: string;
  /** Optional card width override in points. */
  readonly cardWidth?: number;
  /** Optional card height / width ratio (default 1.12). */
  readonly cardAspectRatio?: number;
  /** Optional horizontal spacing between cards in points (default 16). */
  readonly gap?: number;
  /** Optional corner radius for hero cover cards (default 26). */
  readonly cardRadius?: number;
  /** Respect reduced motion override; defaults to `glassReducedMotion.current`. */
  readonly reducedMotion?: boolean;
  /** Called whenever the centered cover changes. */
  readonly onActiveIndexChange?: (index: number, item: GlassCoverFlowItem) => void;
  /** Called when the centered cover is tapped. */
  readonly onSelectItem?: (item: GlassCoverFlowItem, index: number) => void;
  /** Optional haptic feedback hook ('selection' on focus change, 'light' on item open). */
  readonly onHaptic?: (style: 'selection' | 'light') => void;
  /** Optional custom artwork renderer inside the center disc or card body (for icons, badges, or live previews). */
  readonly renderCenterEmblem?: (item: GlassCoverFlowItem, compact: boolean) => void;
  /** Optional custom footer slot rendered between the page dots and the optional shelf grid (e.g. action pills). */
  readonly renderFooter?: (activeItem: GlassCoverFlowItem, activeIndex: number) => void;
}

/** Room in the row for the shadow of the front cover, `0 16 32`, and for how far a side cover drops: a scroll cuts off what leaves it. */
const ROOM = { above: 24, below: 66 };
/** What of that room the row takes up in the page. */
const ROW_PADDING = { above: 8, below: 22 };

/**
 * The glass on a cover, as solid as the cover: a lens without a tint or a lift of its own. Either is laid on in linear light,
 * where a few percent of white turn a black cover gray.
 */
const CLEAR_COAT = {
  glassMaterial: 'crystal',
  glassMode: 'lens',
  glassBlurRadius: 0.04,
  glassTint: 'rgba(255, 255, 255, 0)',
  vibrancyLift: 0,
  glassRigid: true,
} as const;

/** How long the row has to stand for it to be still, and not between two slow frames of a motion. */
const STILL_MS = 250;

/** The edge of the coat that the caption's blur leaves in sight, in points. */
const RIM = 1.5;

interface GlassCoverFlowState {
  scrollX: number;
  activeIndex: number;
  pressingId: string | null;
}

/**
 * Apple Music / Apple TV+ style Cover Flow carousel built on `glass_kit` optical primitives:
 * - 120Hz scroll-driven depth scale, fan tilt, vertical arc, and focus opacity (`GlassCoverFlowMath`).
 * - Full-bleed crystal `LiquidGlass` specular coat over every cover so gyroscope / pointer specular light sweeps across the artwork.
 * - Dynamic 3x3 OKLab `MeshGradient` ambient aura synced to the focused cover.
 * - Progressive `VariableBlur` footer scrim over artwork captions.
 */
export class GlassCoverFlow extends StatefulComponent<GlassCoverFlowViewModel, GlassCoverFlowState> {
  state: GlassCoverFlowState = {
    scrollX: 0,
    activeIndex: 0,
    pressingId: null,
  };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly carouselRef = new ElementRef<ScrollView>();
  private snapTimer: ReturnType<typeof setTimeout> | null = null;
  private lastScrollX = 0;
  private isDragging = false;

  onCreate(): void {
    const initial = this.viewModel.activeIndex;
    if (typeof initial === 'number' && this.viewModel.items.length > 0) {
      const clamped = clamp(Math.round(initial), 0, this.viewModel.items.length - 1);
      const layout = this.layout();
      const x = clamped * layout.stride;
      this.lastScrollX = x;
      this.setState({ activeIndex: clamped, scrollX: x });
    }
  }

  onDestroy(): void {
    this.cancelSnap();
  }

  onViewModelUpdate(prev?: Readonly<GlassCoverFlowViewModel>): void {
    const count = this.viewModel.items.length;
    if (count > 0 && this.state.activeIndex >= count) {
      this.snapToIndex(count - 1, false);
      return;
    }
    if (
      typeof this.viewModel.activeIndex === 'number' &&
      this.viewModel.activeIndex !== prev?.activeIndex &&
      this.viewModel.activeIndex !== this.state.activeIndex &&
      count > 0
    ) {
      this.snapToIndex(this.viewModel.activeIndex, true);
    }
  }

  private layout() {
    const vm = this.viewModel;
    return computeCoverFlowLayout(vm.viewportWidth, {
      cardWidth: vm.cardWidth,
      cardAspectRatio: vm.cardAspectRatio,
      gap: vm.gap,
    });
  }

  private snapToIndex(index: number, animated = true): void {
    const items = this.viewModel.items;
    if (items.length === 0) return;
    const clamped = clamp(Math.round(index), 0, items.length - 1);
    const { stride } = this.layout();
    const targetX = clamped * stride;
    const el = this.carouselRef.single();
    if (el) {
      el.setAttributes({
        contentOffsetX: targetX,
        contentOffsetY: 0,
        contentOffsetAnimated: animated,
      });
    }
    this.lastScrollX = targetX;
    if (clamped !== this.state.activeIndex) {
      this.viewModel.onHaptic?.('selection');
      this.setState({ activeIndex: clamped });
      this.viewModel.onActiveIndexChange?.(clamped, items[clamped]!);
    }
  }

  private cancelSnap(): void {
    if (this.snapTimer !== null) {
      clearTimeout(this.snapTimer);
      this.snapTimer = null;
    }
  }

  /**
   * Brings the row to a cover if it stands still between two: after a wheel, or a drag whose answer
   * (`handleDragEnding`) came too late to be taken.
   */
  private scheduleSnap(): void {
    this.cancelSnap();
    this.snapTimer = setTimeout(() => {
      this.snapTimer = null;
      if (this.isDestroyed() || this.isDragging) return;
      const { stride } = this.layout();
      const nearest = coverFlowNearestIndex(this.lastScrollX, stride, this.viewModel.items.length);
      const targetX = nearest * stride;
      if (Math.abs(targetX - this.lastScrollX) > 1.5) {
        this.snapToIndex(nearest, true);
      }
    }, STILL_MS);
  }

  private readonly handleScroll = (event: ScrollEvent): void => {
    const x = Math.max(0, event.x);
    this.lastScrollX = x;
    const { stride } = this.layout();
    const items = this.viewModel.items;
    const nearest = coverFlowNearestIndex(x, stride, items.length);
    if (nearest !== this.state.activeIndex) {
      this.viewModel.onHaptic?.('selection');
      this.setState({ scrollX: x, activeIndex: nearest });
      if (items[nearest]) {
        this.viewModel.onActiveIndexChange?.(nearest, items[nearest]!);
      }
    } else if (Math.abs(x - this.state.scrollX) > 0.5) {
      this.setState({ scrollX: x });
    }
    if (!this.isDragging) {
      this.scheduleSnap();
    }
  };

  private readonly handleDragStart = (): void => {
    this.isDragging = true;
    this.cancelSnap();
  };

  /** Tells the scroll where to come to rest, so that one motion takes it there from the finger's own speed. */
  private readonly handleDragEnding = (event: ScrollDragEndingEvent): ScrollOffset => {
    const { stride } = this.layout();
    const target = coverFlowProjectedIndex(event.x, event.velocityX ?? 0, stride, this.viewModel.items.length);
    return { x: target * stride, y: 0 };
  };

  private readonly handleDragEnd = (): void => {
    this.isDragging = false;
    this.scheduleSnap();
  };

  private renderVinylArtwork(
    item: GlassCoverFlowItem,
    palette: GlassCoverFlowPalette,
    size: number,
    compact: boolean,
  ): void {
    if (item.imageSrc) {
      <image
        src={item.imageSrc}
        position="absolute"
        top={0}
        left={0}
        right={0}
        bottom={0}
        width="100%"
        height="100%"
        objectFit="cover"
        touchEnabled={false}
      />;
      return;
    }

    const discSize = Math.round(size * (compact ? 0.68 : 0.72));
    const ring2 = Math.round(discSize * 0.74);
    const ring3 = Math.round(discSize * 0.5);
    const core = Math.round(discSize * 0.34);

    <view
      position="absolute"
      top={-Math.round(size * 0.18)}
      left={-Math.round(size * 0.14)}
      width={Math.round(size * 0.85)}
      height={Math.round(size * 0.85)}
      borderRadius={Math.round(size * 0.425)}
      backgroundColor={palette.accentGlow}
      touchEnabled={false}
    />;

    <view
      position="absolute"
      top={Math.round(size * (compact ? 0.12 : 0.1))}
      left={Math.round((size - discSize) * 0.5)}
      width={discSize}
      height={discSize}
      borderRadius={Math.round(discSize * 0.5)}
      backgroundColor="rgba(10, 12, 18, 0.32)"
      borderWidth={1}
      borderColor="rgba(255, 255, 255, 0.24)"
      alignItems="center"
      justifyContent="center"
      touchEnabled={false}
    >
      <view
        width={ring2}
        height={ring2}
        borderRadius={Math.round(ring2 * 0.5)}
        borderWidth={0.75}
        borderColor="rgba(255, 255, 255, 0.16)"
        alignItems="center"
        justifyContent="center"
      >
        <view
          width={ring3}
          height={ring3}
          borderRadius={Math.round(ring3 * 0.5)}
          borderWidth={0.75}
          borderColor="rgba(255, 255, 255, 0.20)"
          alignItems="center"
          justifyContent="center"
        >
          <view
            width={core}
            height={core}
            borderRadius={Math.round(core * 0.5)}
            backgroundColor={palette.discCore}
            borderWidth={1.5}
            borderColor="rgba(255, 255, 255, 0.52)"
            alignItems="center"
            justifyContent="center"
          >
            {this.viewModel.renderCenterEmblem ? (
              this.viewModel.renderCenterEmblem(item, compact)
            ) : (
              <label
                value={coverFlowMonogram(item.title, item.monogram)}
                font={systemSemiboldFont(compact ? 11 : 15)}
                color="#FFFFFF"
                numberOfLines={1}
              />
            )}
          </view>
        </view>
      </view>
    </view>;
  }

  onRender(): void {
    const vm = this.viewModel;
    const items = vm.items;
    if (items.length === 0) return;

    const explicitTheme = vm.theme ?? (vm.dark !== undefined ? (vm.dark ? darkGlassTheme() : lightGlassTheme()) : undefined);
    const theme = this.themeSource.resolve(explicitTheme);
    const isDark = vm.dark ?? !theme.isLight;
    const inkColor = theme.primaryText;
    const mutedColor = theme.secondaryText;
    const reducedMotion = vm.reducedMotion ?? glassReducedMotion.current;

    const activeIdx = clamp(this.state.activeIndex, 0, items.length - 1);
    const activeItem = items[activeIdx]!;
    const activePalette = activeItem.palette ?? coverFlowPaletteFor(activeItem.id);
    const { cardWidth, cardHeight, gap, stride, sidePadding } = this.layout();
    const cardRadius = vm.cardRadius ?? 26;
    const vw = Math.max(240, vm.viewportWidth || 390);
    const gridColW = Math.floor((vw - 32 - 12) / 2);

    const showAmbientMesh = vm.showAmbientMesh !== false;
    const showCaptionScrim = vm.showCaptionScrim !== false;
    const showPageDots = vm.showPageDots !== false && items.length > 1;
    const showShelfGrid = Boolean(vm.showShelfGrid) && items.length > 1;

    <view width="100%" flexShrink={0}>
      {showAmbientMesh ? (
        <view
          position="absolute"
          top={-48}
          left={-20}
          right={-20}
          height={cardHeight + 170}
          opacity={isDark ? 0.58 : 0.42}
          touchEnabled={false}
          accessibilityNavigation="ignored"
        >
          <MeshGradient
            position="absolute"
            top={0}
            left={0}
            right={0}
            bottom={0}
            width="100%"
            height="100%"
            meshColors={isDark ? [...activePalette.meshDark] : [...activePalette.meshLight]}
            touchEnabled={false}
            accessibilityNavigation="ignored"
          />
          <view
            position="absolute"
            left={0}
            right={0}
            bottom={0}
            height={96}
            background={
              isDark
                ? 'linear-gradient(180deg, rgba(14,17,23,0) 0%, rgba(14,17,23,0.92) 100%)'
                : 'linear-gradient(180deg, rgba(245,247,253,0) 0%, rgba(245,247,253,0.96) 100%)'
            }
            touchEnabled={false}
          />
        </view>
      ) : null}

      {vm.sectionTitle ? (
        <view
          width="100%"
          paddingLeft={20}
          paddingRight={20}
          paddingTop={6}
          paddingBottom={10}
          flexDirection="row"
          alignItems="center"
          justifyContent="space-between"
        >
          <label
            value={vm.sectionTitle}
            font={systemSemiboldFont(13)}
            color={mutedColor}
            numberOfLines={1}
          />
          {vm.showCounter !== false ? (
            <label
              value={`${activeIdx + 1} / ${items.length}`}
              font={systemMediumFont(12)}
              color={mutedColor}
              numberOfLines={1}
            />
          ) : null}
        </view>
      ) : null}

      <scroll
        ref={this.carouselRef}
        horizontal={true}
        showsHorizontalScrollIndicator={false}
        bouncesHorizontalWithSmallContent={true}
        width="100%"
        height={cardHeight + ROOM.above + ROOM.below}
        marginTop={ROW_PADDING.above - ROOM.above}
        marginBottom={ROW_PADDING.below + 4 - ROOM.below}
        onScroll={this.handleScroll}
        onDragStart={this.handleDragStart}
        onDragEnding={this.handleDragEnding}
        onDragEnd={this.handleDragEnd}
      >
        <view
          flexDirection="row"
          alignItems="flex-start"
          paddingLeft={sidePadding}
          paddingRight={sidePadding}
          paddingTop={ROOM.above}
          paddingBottom={ROOM.below}
          gap={gap}
        >
          {items.forEach((item, idx) => {
            const palette = item.palette ?? coverFlowPaletteFor(item.id);
            const pose = coverFlowCardPose(
              idx,
              this.state.scrollX,
              stride,
              this.state.pressingId === item.id,
              { reducedMotion },
            );

            <view
              key={item.id}
              width={cardWidth}
              height={cardHeight}
              scaleX={pose.scale}
              scaleY={pose.scale}
              rotation={pose.rotation}
              translationY={pose.translationY}
              opacity={pose.opacity}
              borderRadius={cardRadius}
              boxShadow={
                pose.focus > 0.35
                  ? `0 16 32 ${palette.shadowColor}`
                  : '0 8 18 rgba(0, 0, 0, 0.20)'
              }
              accessibilityId={`glass-coverflow-item-${item.id}`}
              accessibilityCategory="button"
              accessibilityLabel={item.badge ? `${item.title}, ${item.badge}` : item.title}
              onTouchStart={() => this.setState({ pressingId: item.id })}
              onTouchEnd={() => {
                if (this.state.pressingId === item.id) this.setState({ pressingId: null });
              }}
              onTap={() => {
                if (idx !== activeIdx) {
                  this.snapToIndex(idx, true);
                } else {
                  vm.onHaptic?.('light');
                  vm.onSelectItem?.(item, idx);
                }
              }}
            >
              <view
                width="100%"
                height="100%"
                borderRadius={cardRadius}
                background={palette.coverBackground}
                slowClipping={true}
              >
                {this.renderVinylArtwork(item, palette, cardWidth, false)}

                {item.badge ? (
                  <view
                    position="absolute"
                    top={14}
                    left={14}
                    flexDirection="row"
                    alignItems="center"
                    gap={5}
                    paddingLeft={9}
                    paddingRight={10}
                    height={24}
                    borderRadius={12}
                    backgroundColor="rgba(0, 0, 0, 0.34)"
                    borderWidth={0.5}
                    borderColor="rgba(255, 255, 255, 0.28)"
                    touchEnabled={false}
                  >
                    {item.badgeColor ? (
                      <view width={6} height={6} borderRadius={3} backgroundColor={item.badgeColor} />
                    ) : null}
                    <label
                      value={item.badge}
                      font={systemMediumFont(11)}
                      color="rgba(255, 255, 255, 0.94)"
                      numberOfLines={1}
                    />
                  </view>
                ) : null}

                {/* What shows the artwork through itself is of the overlay layer: in the content layer it would
                    show the page's background instead. All of it reads the bare artwork, so the coat comes first
                    and the caption lies on it. */}
                <OpticalView
                  compositorLayer="overlay"
                  position="absolute"
                  top={0}
                  left={0}
                  right={0}
                  bottom={0}
                  touchEnabled={false}
                >
                  {/* Crystal specular coat: responds live to gyroscope / pointer reactive lighting */}
                  <LiquidGlass
                    position="absolute"
                    top={0}
                    left={0}
                    right={0}
                    bottom={0}
                    borderRadius={cardRadius}
                    {...CLEAR_COAT}
                    bevelWidth={16}
                    refractStrength={10}
                    rimIntensity={pose.rimIntensity}
                    innerShadowStrength={0.14}
                    outerStrokeAlpha={0.22}
                    hasShadow={false}
                    touchEnabled={false}
                    accessibilityNavigation="ignored"
                  />
                  {showCaptionScrim ? (
                    <VariableBlur
                      position="absolute"
                      left={RIM}
                      right={RIM}
                      bottom={RIM}
                      height={98}
                      varBlurGradX0={0}
                      varBlurGradY0={0.95}
                      varBlurGradX1={0}
                      varBlurGradY1={0.0}
                      varBlurMaxLod={2.2}
                      glassTint="rgba(10, 12, 18, 0.36)"
                      touchEnabled={false}
                      accessibilityNavigation="ignored"
                    />
                  ) : null}

                  {showCaptionScrim ? (
                    <view
                      position="absolute"
                      left={16}
                      right={16}
                      bottom={15}
                      gap={3}
                      touchEnabled={false}
                    >
                      <label
                        value={item.title}
                        font={systemSemiboldFont(18)}
                        color="#FFFFFF"
                        numberOfLines={1}
                      />
                      {item.subtitle ? (
                        <label
                          value={item.subtitle}
                          font={systemFont(12)}
                          color="rgba(255, 255, 255, 0.78)"
                          numberOfLines={1}
                        />
                      ) : null}
                    </view>
                  ) : null}
                </OpticalView>
              </view>
            </view>;
          })}
        </view>
      </scroll>

      {showPageDots ? (
        <view
          width="100%"
          flexDirection="row"
          alignItems="center"
          justifyContent="center"
          gap={6}
          paddingTop={2}
          paddingBottom={14}
        >
          {items.slice(0, 10).forEach((item, idx) => {
            const selected = idx === activeIdx;
            <view
              key={`dot-${item.id}`}
              width={selected ? 18 : 6}
              height={6}
              borderRadius={3}
              backgroundColor={selected ? inkColor : isDark ? 'rgba(255,255,255,0.22)' : 'rgba(15,23,42,0.18)'}
              onTap={() => this.snapToIndex(idx, true)}
            />;
          })}
        </view>
      ) : null}

      {vm.renderFooter ? vm.renderFooter(activeItem, activeIdx) : null}

      {showShelfGrid ? (
        <view width="100%" paddingLeft={16} paddingRight={16} gap={10}>
          {vm.shelfTitle ? (
            <label
              value={vm.shelfTitle}
              font={systemSemiboldFont(15)}
              color={inkColor}
              numberOfLines={1}
            />
          ) : null}
          <view flexDirection="row" flexWrap="wrap" gap={12}>
            {items.forEach((item, idx) => {
              const palette = item.palette ?? coverFlowPaletteFor(item.id);
              const isSelected = idx === activeIdx;
              const tileSize = Math.max(132, gridColW);
              <view
                key={`shelf-${item.id}`}
                width={tileSize}
                gap={6}
                accessibilityCategory="button"
                accessibilityLabel={item.title}
                onTap={() => {
                  this.snapToIndex(idx, true);
                  if (isSelected) {
                    vm.onHaptic?.('light');
                    vm.onSelectItem?.(item, idx);
                  }
                }}
              >
                <view
                  width={tileSize}
                  height={tileSize}
                  borderRadius={18}
                  background={palette.coverBackground}
                  slowClipping={true}
                  borderWidth={isSelected ? 1.5 : 0.5}
                  borderColor={isSelected ? inkColor : 'rgba(255,255,255,0.18)'}
                >
                  {this.renderVinylArtwork(item, palette, tileSize, true)}
                  <LiquidGlass
                    compositorLayer="overlay"
                    position="absolute"
                    top={0}
                    left={0}
                    right={0}
                    bottom={0}
                    borderRadius={18}
                    {...CLEAR_COAT}
                    bevelWidth={10}
                    refractStrength={7}
                    rimIntensity={isSelected ? 1.65 : 1.05}
                    hasShadow={false}
                    touchEnabled={false}
                    accessibilityNavigation="ignored"
                  />
                </view>
                <view paddingLeft={2} paddingRight={2} gap={1}>
                  <label value={item.title} font={systemMediumFont(13)} color={inkColor} numberOfLines={1} />
                  {item.badge || item.subtitle ? (
                    <label
                      value={item.badge ?? item.subtitle ?? ''}
                      font={systemFont(11)}
                      color={mutedColor}
                      numberOfLines={1}
                    />
                  ) : null}
                </view>
              </view>;
            })}
          </view>
        </view>
      ) : null}
    </view>;
  }
}
