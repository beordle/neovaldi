import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ChatPalette } from '../chat/ChatPalette';
import { MARGIN } from './LiquidGeometry';
import { liquidSurfaces } from './LiquidSurface';

export const HEADER_HEIGHT = 46;
const BUTTON = 40;

export interface LiquidHeaderViewModel {
  title: string;
  top: number;
  palette: ChatPalette;
  dark: boolean;
  slow: boolean;
  onToggleDark: () => void;
  onToggleSlow: () => void;
  /** How much room its children have under the title. */
  bodyHeight: number;
  /** Whether the children are out. Without `onToggleOpen` they always are. */
  open: boolean;
  onToggleOpen?: () => void;
  children?: unknown;
}

/** The top of a screen that tries things out: one piece of ground glass that grows down to hold what is chosen between. */
export class LiquidHeader extends Component<LiquidHeaderViewModel> {
  onRender(): void {
    const { title, top, palette, dark, slow, bodyHeight, open, onToggleDark, onToggleSlow, onToggleOpen } = this.viewModel;
    <LiquidGlass
      {...liquidSurfaces('ground', palette).read}
      position="absolute"
      left={MARGIN}
      right={MARGIN}
      top={top}
      height={HEADER_HEIGHT + (open ? bodyHeight : 0)}
      borderRadius={HEADER_HEIGHT / 2}
    >
      <layout position="absolute" left={18} right={4} top={0} height={HEADER_HEIGHT} flexDirection="row" alignItems="center">
        <label value={title} font={systemBoldFont(17)} color={palette.ink} flexGrow={1} flexShrink={1} />
        <GlassPressable
          width={BUTTON}
          height={BUTTON}
          borderRadius={pillRadius(BUTTON)}
          justifyContent="center"
          alignItems="center"
          accessibilityLabel={slow ? '恢复原速' : '慢放动画'}
          onTap={onToggleSlow}
        >
          <label value={slow ? '¼×' : '1×'} font={systemBoldFont(14)} color={slow ? palette.mark : palette.ink} />
        </GlassPressable>
        {this.renderButton(dark ? 'sun' : 'moon', dark ? '切换到浅色' : '切换到深色', palette.ink, onToggleDark)}
        {onToggleOpen !== undefined
          ? this.renderButton(open ? 'chevronUp' : 'chevronDown', open ? '收起试验' : '展开试验', palette.ink, onToggleOpen)
          : undefined}
      </layout>
      <view
        position="absolute"
        left={10}
        right={10}
        top={HEADER_HEIGHT}
        height={bodyHeight}
        opacity={open ? 1 : 0}
        touchEnabled={open}
      >
        <slot />
      </view>
    </LiquidGlass>;
  }

  private renderButton(icon: GlassIconName, label: string, color: string, onTap: () => void): void {
    <GlassPressable
      width={BUTTON}
      height={BUTTON}
      borderRadius={pillRadius(BUTTON)}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel={label}
      onTap={onTap}
    >
      <GlassIcon name={icon} size={20} color={color} />
    </GlassPressable>;
  }
}
