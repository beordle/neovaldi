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

  // The bubble goes to the finger as it lands. The bar keeps the page still under a sliding finger.
  private readonly drag = new DragGesture(this, {
    claimsScroll: true,
    onBegin: sample => {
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

  private onBarLayout = (frame: ElementFrame): void => {
    this.barWidth = frame.width;
  };

  private emojiUnder(sample: DragSample): number {
    // The emojis are spread evenly between the paddings, so each owns an equal slice of that span.
    const slot = this.barWidth > 0 ? (this.barWidth - BAR_PADDING * 2) / REACTION_EMOJIS.length : UNMEASURED_SLOT;
    return clamp(Math.floor((sample.x - BAR_PADDING) / slot), 0, REACTION_EMOJIS.length - 1);
  }

  onRender(): void {
    const { primaryText, trackTint, selectionTint, selectionText, accentText } = this.themeSource.resolve();
    const selected = REACTION_EMOJIS[this.state.reactionIdx];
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
        height={54}
        borderRadius={pillRadius(54)}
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
        {REACTION_EMOJIS.forEach((em, ei) => {
          const sel = this.state.reactionIdx === ei;
          if (!sel) {
            // No glass of its own: a second glass inside the bar would show the wallpaper again as a patch.
            <view
              key={em.name}
              width={36}
              height={36}
              borderRadius={18}
              justifyContent="center"
              alignItems="center"
              accessibilityLabel={em.name}
              onTap={this.emojiHandlers[ei]}
            >
              <GlassIcon name={em.icon} size={22} color={primaryText} />
            </view>;
            return;
          }
          <LiquidGlass
            key={em.name}
            width={44}
            height={44}
            borderRadius={22}
            glassBlurRadius={0.6}
            glassTint={selectionTint}
            bevelWidth={10}
            refractStrength={14}
            justifyContent="center"
            alignItems="center"
            accessibilityLabel={em.name}
            onTap={this.emojiHandlers[ei]}
          >
            <GlassIcon name={em.icon} size={26} color={selectionText} />
          </LiquidGlass>;
        })}
      </LiquidGlass>
    </ExhibitCard>;
  }
}
