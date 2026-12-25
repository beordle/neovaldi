import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { chatPalette } from '../chat/ChatPalette';
import { liquidSurfaces } from '../liquid/LiquidSurface';
import { ShowroomName, SHOWROOMS } from './Showrooms';

export interface ShowroomSwitcherViewModel {
  current: ShowroomName;
  onSelect: (name: ShowroomName) => void;
}

interface ShowroomSwitcherState {
  open: boolean;
  width: number;
  height: number;
  /** Where the middle of the handle is, as a share of the height, and how far a finger has it from there. */
  place: number;
  pull: number;
}

const HANDLE = { width: 30, height: 62 };
/** This much of the handle is past the edge, so that it grows out of it. */
const SUNK = 8;
const PANEL_WIDTH = 196;
const PADDING = 6;
const EDGE = 10;
/** How near the ends of the screen the handle goes. */
const CLEAR = 110;
const GROUP = 77;

/**
 * The way from any screen to any other: a drop of glass on the right edge, the same on every screen.
 * A tap has the list flow out of it; it can be slid along the edge out of the way of what it covers.
 */
export class ShowroomSwitcher extends StatefulComponent<ShowroomSwitcherViewModel, ShowroomSwitcherState> {
  state: ShowroomSwitcherState = { open: false, width: 0, height: 0, place: 0.44, pull: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    settle: GlassMotion.settle,
    onMove: ({ deltaY }) => this.setState({ pull: deltaY }),
    onEnd: () => this.setState({ place: this.middle / Math.max(1, this.state.height), pull: 0 }),
  });

  private onLayout = ({ width, height }: ElementFrame): void => {
    if (width !== this.state.width || height !== this.state.height) {
      this.setState({ width, height });
    }
  };
  private toggle = (): void => this.animate(GlassMotion.open, () => this.setState({ open: !this.state.open }));
  private close = (): void => this.animate(GlassMotion.dismiss, () => this.setState({ open: false }));
  private readonly choose = SHOWROOMS.map(({ name }) => (): void => {
    this.close();
    if (name !== this.viewModel.current) {
      this.viewModel.onSelect(name);
    }
  });

  private get middle(): number {
    const { place, pull, height } = this.state;
    return clamp(place * height + pull, CLEAR, Math.max(CLEAR, height - CLEAR));
  }

  onRender(): void {
    const { open, width, height } = this.state;
    const panelHeight = SHOWROOMS.length * GLASS_METRICS.height.menuRow + PADDING * 2;
    const { middle } = this;
    const panelTop = clamp(middle - panelHeight / 2, 16, Math.max(16, height - panelHeight - 16));
    const right = width - HANDLE.width + SUNK;
    <OpticalView
      compositorLayer="overlay"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      touchEnabled={open}
      onLayout={this.onLayout}
    >
      {open ? (
        <view key="outside" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel="收起页面列表" onTap={this.close} />
      ) : undefined}
      {width > 0 ? this.renderGlass(open, middle, panelTop, panelHeight, right) : undefined}
    </OpticalView>;
    // The handle takes touches while the layer under the list lets them all through.
    if (width > 0) {
      <view
        key="handle"
        position="absolute"
        left={width - HANDLE.width - 8}
        top={middle - HANDLE.height / 2}
        width={HANDLE.width + 8}
        height={HANDLE.height}
        touchEnabled={!open}
        accessibilityLabel={open ? undefined : '切换页面'}
        onTap={this.toggle}
        {...this.drag.handlers}
      />;
    }
  }

  private renderGlass(open: boolean, middle: number, panelTop: number, panelHeight: number, right: number): void {
    const palette = chatPalette(true);
    const surface = liquidSurfaces('ground', palette).read;
    const { width } = this.state;
    <LiquidGlass
      key="drop"
      {...surface}
      mergeGroup={GROUP}
      position="absolute"
      left={right}
      top={middle - HANDLE.height / 2}
      width={HANDLE.width}
      height={HANDLE.height}
      borderRadius={HANDLE.width / 2}
      justifyContent="center"
      alignItems="center"
      paddingRight={SUNK - 2}
      touchEnabled={false}
    >
      <GlassIcon name={open ? 'chevronRight' : 'chevronLeft'} size={18} color={palette.ink} />
    </LiquidGlass>;
    // Closed, it has no size: of any size it would swell the handle.
    <LiquidGlass
      key="list"
      {...surface}
      mergeGroup={GROUP}
      position="absolute"
      left={open ? width - PANEL_WIDTH - EDGE - 12 : right + HANDLE.width / 2}
      top={open ? panelTop : middle}
      width={open ? PANEL_WIDTH : 0}
      height={open ? panelHeight : 0}
      borderRadius={open ? 24 : 0}
      clipToBounds={true}
      touchEnabled={open}
    >
      <layout position="absolute" right={PADDING} top={PADDING} width={PANEL_WIDTH - PADDING * 2}>
        {open
          ? SHOWROOMS.forEach(({ name, label, icon }, i) => {
              <GlassMenuRow
                key={`row-${name}`}
                title={label}
                icon={icon}
                selected={name === this.viewModel.current}
                theme={palette.theme}
                onTap={this.choose[i]}
              />;
            })
          : undefined}
      </layout>
    </LiquidGlass>;
  }
}
