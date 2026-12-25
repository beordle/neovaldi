import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassAnchorBounds } from './GlassAnchor';
import { GlassMaterial } from './GlassAttributes';
import { GlassFocusGroup } from './GlassFocusGroup';
import { GlassIcon } from './GlassIcon';
import { listMoveOf } from './GlassListKeys';
import { GlassListScroll } from './GlassListScroll';
import { GlassMaterials } from './GlassMaterials';
import { facePose, growFrom, MORPH_ROUND_RADIUS, MorphPose, rowsPose } from './GlassMenuMorph';
import { GlassMenuRow } from './GlassMenuRow';
import { GlassMenuPresentation, GlassMenuProvider, GlassMenuStore } from './GlassMenuStore';
import { GLASS_METRICS } from './GlassMetrics';
import { GlassOverlay } from './GlassOverlay';
import { GlassStoreReader } from './GlassStore';
import { LiquidGlass, OpticalView } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height, radius, spacing } = GLASS_METRICS;

const MENU_WIDTH = GLASS_METRICS.space(56);
/** From the top of one row to the top of the next. */
const ROW_STEP = height.menuRow + spacing.rowGap;

export interface GlassMenuHostViewModel {
  /** What a menu keeps to the edges of the screen. `side` defaults to 16, the others to 0. */
  top?: number;
  bottom?: number;
  side?: number;
  glassMaterial?: GlassMaterial;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

interface GlassMenuHostState {
  width: number;
  height: number;
}

/** The attributes that draw an element in `pose`. */
function posed(pose: MorphPose): Record<string, number> {
  return {
    scaleX: pose.scale,
    scaleY: pose.scale,
    translationX: pose.translationX,
    translationY: pose.translationY,
    opacity: pose.opacity,
    contentBlur: pose.blur,
  };
}

/**
 * Draws the menu of whichever `GlassMenuButton` was tapped: one for the app, inside its
 * `GlassMenuProvider`, as the last child of the element that fills the root. While no menu is
 * out it draws nothing and takes no touches.
 *
 * The menu is one piece of glass, the button's own. It grows from the button's place and shape
 * into the menu's, while the button's icon grows with it out of focus and the rows come into
 * focus at the size the glass has, and it goes back the same way.
 */
export class GlassMenuHost extends StatefulComponent<GlassMenuHostViewModel, GlassMenuHostState> {
  state: GlassMenuHostState = { width: 0, height: 0 };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly menus = new GlassStoreReader<GlassMenuPresentation | undefined, GlassMenuStore>(this, GlassMenuProvider);
  private readonly scroll = new GlassListScroll(this);
  private renderedSerial = -1;
  private shownHighlight = -1;
  private readonly tapHandlers: Array<() => void> = [];

  /** Keyboard focus that Tab has taken into the menu is on a row; the arrows take it, and the highlight, to another. */
  private readonly rows: GlassFocusGroup = new GlassFocusGroup((index, press) => {
    const move = listMoveOf(press);
    if (move === undefined) {
      return false;
    }
    const next = this.menus.store?.moveHighlight(move, index);
    if (next !== undefined && next >= 0) {
      this.rows.focus(next);
    }
    return true;
  });

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };

  private onDismiss = (): void => this.menus.store?.dismiss();

  private tapHandler(index: number): () => void {
    let handler = this.tapHandlers[index];
    if (handler === undefined) {
      handler = () => this.menus.store?.choose(index);
      this.tapHandlers[index] = handler;
    }
    return handler;
  }

  private showHighlighted(): void {
    const menu = this.menus.read();
    if (this.isDestroyed() || menu === undefined || menu.highlighted === this.shownHighlight) {
      return;
    }
    this.shownHighlight = menu.highlighted;
    if (menu.highlighted >= 0) {
      this.scroll.show(menu.highlighted * ROW_STEP, height.menuRow);
    }
  }

  onRender(): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const menu = this.menus.read();
    <view position="absolute" left={0} top={0} width="100%" height="100%" touchEnabled={false} onLayout={this.onLayout} />;
    <GlassOverlay open={menu !== undefined && menu.open} onDismiss={this.onDismiss} placement="free" transition="none" anchored={true}>
      {menu !== undefined && this.state.width > 0 ? this.renderMenu(menu, theme) : undefined}
    </GlassOverlay>;
    // Once the rows of this render are in place.
    this.renderer.onRenderComplete(() => this.showHighlighted());
  }

  private renderMenu(menu: GlassMenuPresentation, theme: GlassTheme): void {
    const { top, bottom, side, glassMaterial } = this.viewModel;
    const bounds: GlassAnchorBounds = {
      width: this.state.width,
      height: this.state.height,
      top: top ?? 0,
      bottom: bottom ?? 0,
      side: side ?? spacing.gap * 2,
    };
    const { serial, open, anchor, face, items, highlighted } = menu;
    if (serial !== this.renderedSerial) {
      this.renderedSerial = serial;
      this.shownHighlight = -1;
      this.scroll.reset();
    }
    const count = items.length;
    const content = count * ROW_STEP - spacing.rowGap + spacing.menuPadding * 2;
    const menuHeight = Math.min(content, bounds.height - bounds.top - bounds.bottom);
    const frame = growFrom(anchor, MENU_WIDTH, menuHeight, bounds);
    <LiquidGlass
      {...(open ? GlassMaterials.sheet : { ...GlassMaterials.chrome, edrSpecularGain: 1.4 })}
      // Another surface for each menu, so that one does not travel from where the last one was.
      key={`menu${serial}`}
      position="absolute"
      left={open ? frame.left : anchor.x}
      top={open ? frame.top : anchor.y}
      width={open ? frame.width : anchor.width}
      height={open ? frame.height : anchor.height}
      borderRadius={open ? radius.panel : MORPH_ROUND_RADIUS}
      glassTint={open ? theme.panelTint : theme.chromeTint}
      glassMaterial={glassMaterial}
      clipToBounds={true}
      touchEnabled={open}
    >
      <OpticalView
        position="absolute"
        left={0}
        top={0}
        width={anchor.width}
        height={anchor.height}
        justifyContent="center"
        alignItems="center"
        touchEnabled={false}
        accessibilityNavigation="ignored"
        {...posed(facePose(open, anchor, frame))}
      >
        <GlassIcon name={face.icon} size={face.iconSize} color={theme.primaryText} />
      </OpticalView>
      <OpticalView
        position="absolute"
        left={0}
        top={0}
        width={frame.width}
        height={frame.height}
        flexDirection="column"
        padding={spacing.menuPadding}
        accessibilityNavigation={open ? undefined : 'ignored'}
        {...posed(rowsPose(open, anchor, frame))}
      >
        <scroll
          ref={this.scroll.ref}
          {...this.scroll.handlers}
          width="100%"
          flexGrow={1}
          flexShrink={1}
          flexBasis={0}
          bounces={false}
          showsVerticalScrollIndicator={content > menuHeight}
        >
          {items.forEach((item, index) => {
            const last = index === count - 1;
            <GlassMenuRow
              key={`row${index}`}
              title={item.title}
              icon={item.icon}
              detail={item.detail}
              role={item.role}
              enabled={item.enabled}
              selected={item.selected}
              highlighted={index === highlighted}
              divided={!last}
              marginBottom={last ? 0 : spacing.rowGap}
              elementRef={this.rows.item(index)}
              theme={this.viewModel.theme}
              onTap={this.tapHandler(index)}
            />;
          })}
        </scroll>
      </OpticalView>
    </LiquidGlass>;
  }
}
