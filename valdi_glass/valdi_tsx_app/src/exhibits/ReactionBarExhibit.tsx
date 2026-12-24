import { DragGesture, DragSample } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

const REACTION_EMOJIS: Array<{ icon: GlassIconName; name: string }> = [
  { icon: 'thumbsUp', name: '赞同' },
  { icon: 'heart',    name: '喜欢' },
  { icon: 'star',     name: '收藏' },
  { icon: 'bolt',     name: '震撼' },
  { icon: 'sparkle',  name: '惊艳' },
  { icon: 'flame',    name: '燃爆' },
];

const BAR_HEIGHT = 54;
/** The bubble around the selected emoji, at rest and under a finger. */
const BUBBLE_SIZE = 44;
const LIFTED_BUBBLE_SIZE = 50;
/** How much larger the selected emoji is drawn. */
const SELECTED_SCALE = 1.18;
/** Padding between the bar's edge and its first and last emoji. */
const BAR_PADDING = 10;
/** Width of one emoji's slice of the bar, assumed until the bar has been measured. */
const UNMEASURED_SLOT = 52;

interface ReactionBarState {
  reactionIdx: number; // selected emoji, or the one under the finger
  reactionHover: boolean; // whether a finger is on the bar, which lifts the bubble
  barWidth: number; // 0 until the bar has been measured
}

/** Emoji reaction bar: slide a finger along it and the emoji underneath lifts into a glass bubble. */
export class ReactionBarExhibit extends Exhibit<ExhibitViewModel, ReactionBarState> {
  state: ReactionBarState = { reactionIdx: 1, reactionHover: false, barWidth: 0 };

  /** The emoji chosen when the finger landed, which a touch the page takes away goes back to. */
  private indexAtTouch = 0;

  // The bubble goes to the finger as it lands. A finger going up or down scrolls the page instead.
  private readonly drag = new DragGesture(this, {
    axis: 'horizontal',
    onBegin: sample => {
      this.indexAtTouch = this.state.reactionIdx;
      this.setState({ reactionIdx: this.emojiUnder(sample), reactionHover: true });
    },
    onMove: sample => {
      // The bubble steps from one emoji to the next, so each step moves it as a selection does.
      const idx = this.emojiUnder(sample);
      if (idx !== this.state.reactionIdx) {
        this.animateSpring({ reactionIdx: idx }, GlassMotion.select);
      }
    },
    onEnd: () => {
      this.setState({ reactionHover: false });
    },
    onCancel: () => {
      this.setState({ reactionHover: false, reactionIdx: this.indexAtTouch });
    },
  });

  private readonly emojiHandlers = REACTION_EMOJIS.map((_, index) => () => {
    this.animateSpring({ reactionIdx: index }, GlassMotion.select);
  });

  protected memoryKey(): string {
    return 'reactionBar';
  }

  protected restingState(): Partial<ReactionBarState> {
    return { reactionHover: false };
  }

  /** Width of one emoji's slice of the bar; 0 until the bar has been measured. */
  private slotWidth(): number {
    return Math.max(0, this.state.barWidth - BAR_PADDING * 2) / REACTION_EMOJIS.length;
  }

  private onBarLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.barWidth) {
      this.setState({ barWidth: frame.width });
    }
  };

  private emojiUnder(sample: DragSample): number {
    // The emojis are spread evenly between the paddings, so each owns an equal slice of that span.
    const slot = this.slotWidth() || UNMEASURED_SLOT;
    return clamp(Math.floor((sample.x - BAR_PADDING) / slot), 0, REACTION_EMOJIS.length - 1);
  }

  onRender(): void {
    const { primaryText, trackTint, selectionTint, selectionText, accentText } = this.themeSource.resolve();
    const { reactionIdx, reactionHover } = this.state;
    const selected = REACTION_EMOJIS[reactionIdx];
    const slot = this.slotWidth();
    const bubble = reactionHover ? LIFTED_BUBBLE_SIZE : BUBBLE_SIZE;
    <ExhibitCard
      material="row"
      width="100%"
      height={118}
      marginBottom={spacing.cardGap}
      flexDirection="column"
    >
      <view flexDirection="row" justifyContent="space-between" alignItems="center" height={20} marginBottom={12}>
        <label {...type.title} value="Emoji Reaction · 表情回应条" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <layout flexDirection="row" alignItems="center" height={18}>
          <GlassIcon name={selected.icon} size={14} color={accentText} marginRight={4} />
          <label {...type.labelStrong} value={selected.name} color={accentText} />
        </layout>
      </view>
      <LiquidGlass
        width="100%"
        height={BAR_HEIGHT}
        borderRadius={pillRadius(BAR_HEIGHT)}
        glassBlurRadius={1.4}
        glassTint={trackTint}
        bevelWidth={14}
        refractStrength={16}
        rimIntensity={1.2}
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        paddingLeft={BAR_PADDING}
        paddingRight={BAR_PADDING}
        onLayout={this.onBarLayout}
        {...this.drag.handlers}
      >
        {/* One bubble, which slides from emoji to emoji and swells under the finger. */}
        {slot > 0 ? (
          <LiquidGlass
            key="bubble"
            position="absolute"
            left={BAR_PADDING + (reactionIdx + 0.5) * slot - bubble / 2}
            top={(BAR_HEIGHT - bubble) / 2}
            width={bubble}
            height={bubble}
            borderRadius={pillRadius(bubble)}
            glassBlurRadius={0.6}
            glassTint={selectionTint}
            bevelWidth={10}
            refractStrength={14}
          />
        ) : undefined}
        {REACTION_EMOJIS.forEach((em, ei) => {
          const on = reactionIdx === ei;
          <view
            key={em.name}
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={BUBBLE_SIZE}
            justifyContent="center"
            alignItems="center"
            scaleX={on ? SELECTED_SCALE : 1}
            scaleY={on ? SELECTED_SCALE : 1}
            accessibilityCategory="radio"
            accessibilityLabel={em.name}
            accessibilityStateSelected={on}
            onTap={this.emojiHandlers[ei]}
          >
            <GlassIcon name={em.icon} size={22} color={on ? selectionText : primaryText} />
          </view>;
        })}
      </LiquidGlass>
    </ExhibitCard>;
  }
}
