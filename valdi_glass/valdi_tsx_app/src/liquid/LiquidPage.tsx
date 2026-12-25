import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ChatPalette, chatPalette } from '../chat/ChatPalette';
import { LiquidStage } from './LiquidGeometry';
import { HEADER_HEIGHT, LiquidHeader } from './LiquidHeader';

/** What the host tells a screen that fills the window. */
export interface LiquidPageViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardInset?: number;
}

/** What every such screen keeps; each adds its own to it. */
export interface LiquidPageState {
  width: number;
  height: number;
  /** The keyboard's height, which follows the host's in an animation. */
  keyboardInset: number;
  dark: boolean;
  slow: boolean;
}

/** Of a screen that has just been made. */
export const LIQUID_PAGE_START: LiquidPageState = { width: 0, height: 0, keyboardInset: 0, dark: true, slow: false };

/** What a screen draws its page with. */
export interface LiquidPageFrame {
  /** Where there is room; undefined until the screen has been laid out. */
  stage?: LiquidStage;
  /** Where the page starts, under the header with everything in it out. */
  headerEnd: number;
  height: number;
  palette: ChatPalette;
  slowness: number;
}

/** The header's own words. */
export interface LiquidPageHeader {
  title: string;
  /** How much room `renderTrials` has under the title. */
  bodyHeight: number;
  /** For a header that can be closed over what is in it. */
  closing?: { open: boolean; onToggle: () => void };
}

const COLUMN_WIDTH = 430;
const SLOWNESS = 4;

/**
 * A screen that tries liquid glass out: a wallpaper, one column, and a header with the theme and
 * the slow motion in it. A screen adds the page, and what its header offers to choose between.
 */
export abstract class LiquidPage<State extends LiquidPageState> extends StatefulComponent<LiquidPageViewModel, State> {
  /** Starts from `LIQUID_PAGE_START`. */
  abstract state: Readonly<State>;

  private readonly themeStore = new GlassThemeStore(chatPalette(LIQUID_PAGE_START.dark).theme);

  protected abstract header(): LiquidPageHeader;
  /** What the header offers, laid out in its body. */
  protected abstract renderTrials(palette: ChatPalette): void;
  /** The page. It calls `renderHeader` where the header belongs. */
  protected abstract renderPage(frame: LiquidPageFrame): void;

  private setPage(change: Partial<LiquidPageState>): void {
    this.setState(change as Partial<State>);
  }

  private onRootLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setPage({ width: frame.width, height: frame.height });
    }
  };
  private onToggleSlow = (): void => this.setPage({ slow: !this.state.slow });
  private onToggleDark = (): void => {
    const dark = !this.state.dark;
    this.setPage({ dark });
    this.themeStore.set(chatPalette(dark).theme);
  };

  onViewModelUpdate(): void {
    const keyboardInset = this.viewModel?.keyboardInset ?? 0;
    if (keyboardInset !== this.state.keyboardInset) {
      animateChange(this, GlassMotion.settle, () => this.setPage({ keyboardInset }));
    }
  }

  private headerTop(): number {
    return Math.max(12, (this.viewModel?.safeAreaTop ?? 0) + 6);
  }

  private frame(): LiquidPageFrame {
    const { width, height, keyboardInset, dark, slow } = this.state;
    const headerEnd = this.headerTop() + HEADER_HEIGHT + this.header().bodyHeight;
    const bottomInset = this.viewModel?.safeAreaBottom ?? 0;
    return {
      stage:
        width > 0 && height > 0
          ? { width: Math.min(width, COLUMN_WIDTH), height, bottomInset, keyboardInset, top: headerEnd }
          : undefined,
      headerEnd,
      height,
      palette: chatPalette(dark),
      slowness: slow ? SLOWNESS : 1,
    };
  }

  onRender(): void {
    const frame = this.frame();
    <GlassThemeProvider value={this.themeStore}>
      <view width="100%" height="100%" alignItems="center" onLayout={this.onRootLayout}>
        <MeshGradient
          compositorLayer="background"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          meshColors={frame.palette.theme.wallpaper}
        />
        <layout width="100%" maxWidth={COLUMN_WIDTH} height="100%">
          {this.renderPage(frame)}
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
  }

  protected renderHeader(): void {
    const { dark, slow } = this.state;
    const { title, bodyHeight, closing } = this.header();
    const palette = chatPalette(dark);
    <LiquidHeader
      title={title}
      top={this.headerTop()}
      palette={palette}
      dark={dark}
      slow={slow}
      onToggleDark={this.onToggleDark}
      onToggleSlow={this.onToggleSlow}
      open={closing?.open ?? true}
      onToggleOpen={closing?.onToggle}
      bodyHeight={bodyHeight}
    >
      {this.renderTrials(palette)}
    </LiquidHeader>;
  }
}
