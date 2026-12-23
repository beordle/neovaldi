import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

const REACTION_EMOJIS: Array<{ icon: GlassIconName; name: string; color: string }> = [
  { icon: 'thumbsUp', name: '赞同', color: '#0A84FF' },
  { icon: 'heart',    name: '喜欢', color: '#FF2D55' },
  { icon: 'star',     name: '收藏', color: '#FF9500' },
  { icon: 'bolt',     name: '震撼', color: '#AF52DE' },
  { icon: 'sparkle',  name: '惊艳', color: '#5AC8FA' },
  { icon: 'flame',    name: '燃爆', color: '#FF453A' },
];

/** Padding between the bar's edge and its first and last emoji. */
const BAR_PADDING = 10;
/** Width of one emoji's slice of the bar, assumed until the bar has been measured. */
const UNMEASURED_SLOT = 52;

interface ReactionBarState {
  reactionIdx: number; // selected emoji, or the one under the finger
  reactionHover: boolean;
}

/** Emoji reaction bar: slide a finger along it and the emoji underneath lifts into a glass bubble. */
export class ReactionBarExhibit extends Exhibit<ExhibitViewModel, ReactionBarState> {
  state: ReactionBarState = { reactionIdx: 1, reactionHover: false };

  // Measured width of the bar; 0 until the first layout pass.
  private barWidth = 0;

  private readonly emojiHandlers = REACTION_EMOJIS.map((_, index) => () => {
    this.animateSpring({ reactionIdx: index }, GlassMotion.select);
  });

  protected memoryKey(): string {
    return 'reactionBar';
  }

  protected restingState(): Partial<ReactionBarState> {
    return { reactionHover: false };
  }

  private onBarLayout = (frame: ElementFrame): void => {
    this.barWidth = frame.width;
  };

  private onTouch = (e: TouchPointEvent): void => {
    // The emojis are spread evenly between the paddings, so each owns an equal slice of that span.
    const slot = this.barWidth > 0 ? (this.barWidth - BAR_PADDING * 2) / REACTION_EMOJIS.length : UNMEASURED_SLOT;
    const idx = Math.max(0, Math.min(REACTION_EMOJIS.length - 1, Math.floor((e.x - BAR_PADDING) / slot)));
    if (idx !== this.state.reactionIdx || !this.state.reactionHover) {
      this.animateSpring({ reactionIdx: idx, reactionHover: true }, GlassMotion.select);
    }
  };

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) {
      this.onTouchEnd();
      return;
    }
    this.onTouch(e);
  };

  private onTouchEnd = (): void => {
    if (this.state.reactionHover) {
      this.animateSpring({ reactionHover: false });
    }
  };

  onRender(): void {
    const { isLight, primaryText, cardTint, liveRefract, activeMaterial, cardBlur } = this.viewModel.t;
    const selected = REACTION_EMOJIS[this.state.reactionIdx];
    <LiquidGlass
      {...GlassMaterials.row}
      width="100%"
      height={118}
      marginBottom={14}
      borderRadius={26}
      glassBlurRadius={cardBlur}
      glassTint={cardTint}
      refractStrength={liveRefract}
      glassMaterial={activeMaterial}
      flexDirection="column"
      padding={14}
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={20} marginBottom={12}>
        <label value="Emoji Reaction · 表情回应条" font={systemBoldFont(14)} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} height={18} />
        <layout flexDirection="row" alignItems="center" height={18}>
          <GlassIcon name={selected.icon} size={14} color={selected.color} marginRight={4} />
          <label value={selected.name} font={systemBoldFont(12)} color={selected.color} height={18} />
        </layout>
      </view>
      <LiquidGlass
        width="100%"
        height={54}
        borderRadius={27}
        glassBlurRadius={1.4}
        glassTint={isLight ? 'rgba(255,255,255,0.62)' : 'rgba(24,28,44,0.52)'}
        bevelWidth={14}
        refractStrength={16}
        rimIntensity={1.2}
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        paddingLeft={BAR_PADDING}
        paddingRight={BAR_PADDING}
        onLayout={this.onBarLayout}
        onTouchStart={this.onTouch}
        onDrag={this.onDrag}
        onTouchEnd={this.onTouchEnd}
      >
        {REACTION_EMOJIS.forEach((em, ei) => {
          const sel = this.state.reactionIdx === ei;
          <LiquidGlass
            width={sel ? 44 : 36}
            height={sel ? 44 : 36}
            borderRadius={sel ? 22 : 18}
            glassBlurRadius={sel ? 0.6 : 0.2}
            glassTint={sel ? 'rgba(255,255,255,0.34)' : 'rgba(0,0,0,0)'}
            bevelWidth={sel ? 10 : 0}
            refractStrength={sel ? 14 : 0}
            justifyContent="center"
            alignItems="center"
            accessibilityLabel={em.name}
            onTap={this.emojiHandlers[ei]}
          >
            <GlassIcon name={em.icon} size={sel ? 26 : 22} color="#FFFFFF" />
          </LiquidGlass>;
        })}
      </LiquidGlass>
    </LiquidGlass>;
  }
}
