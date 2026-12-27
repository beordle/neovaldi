import { mixColors } from 'glass_kit/src/GlassColor';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { rectAt } from '../liquid/LiquidGeometry';
import { GlassShell } from '../wall/GlassShell';
import { inFocus } from '../wall/WallGeometry';
import { SiteGlow } from './SiteGlow';
import { shellAround, Site, siteAt } from './Sites';
import { PickPlayState } from '../play/PickPlay';
import { HELD, PUT_BACK, SiteWallPlay } from './SiteWallPlay';

interface FocusState extends PickPlayState {
  /** What is in the middle of the screen, in sites from the first; a part of one on the way. */
  column: number;
  row: number;
  pullX: number;
  pullY: number;
}

const COLUMNS = 7;
const ROWS = 7;
const SITE = shellAround(126);
const GAP = 14;
/** Past its edge the wall gives this much, in sites. */
const GIVE = 0.35;
/** A flick passes no more sites than this. */
const MOST_PASSED = 2;
/** As far as a site can be from the middle and still be seen. */
const SEEN = { columns: 2.6, rows: 3.6 };

/** A wall that goes by under the finger: whatever comes to the middle rises out of it, and the rest make room. */
export class FocusPlay extends SiteWallPlay<FocusState> {
  state: FocusState = { column: 3, row: 3, pullX: 0, pullY: 0 };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.settle,
    onMove: ({ deltaX, deltaY }) => this.put({ pullX: -deltaX / (SITE.width + GAP), pullY: -deltaY / (SITE.height + GAP) }),
    onEnd: ({ flickX, flickY }) => {
      const { column, row } = this.now;
      const rest = (at: number, flick: number, count: number): number =>
        clamp(Math.round(at - clamp(flick, -MOST_PASSED, MOST_PASSED)), 0, count - 1);
      this.put({ column, row, pullX: 0, pullY: 0 });
      this.flow({ column: rest(column, flickX / SITE.width, COLUMNS), row: rest(row, flickY / SITE.height, ROWS) });
    },
  });
  private get now(): { column: number; row: number } {
    const { column, row, pullX, pullY } = this.state;
    return { column: clamp(column + pullX, -GIVE, COLUMNS - 1 + GIVE), row: clamp(row + pullY, -GIVE, ROWS - 1 + GIVE) };
  }
  private readonly touch = Array.from({ length: COLUMNS * ROWS }, (_, i) => (): void => {
    const column = i % COLUMNS;
    const row = Math.floor(i / COLUMNS);
    if (column === this.state.column && row === this.state.row) {
      this.pick(i);
    } else {
      this.flow({ column, row });
    }
  });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { column, row } = this.now;
    <SiteGlow key="glow" light={lightAt(column, row, 'light')} tint={lightAt(column, row, 'tint')} />;
    this.renderThings(
      heldOf => this.touch.forEach((touch, i) => {
        const dx = (i % COLUMNS) - column;
        const dy = Math.floor(i / COLUMNS) - row;
        if (Math.abs(dx) > SEEN.columns || Math.abs(dy) > SEEN.rows) {
          return;
        }
        const site = siteOn(i % COLUMNS, Math.floor(i / COLUMNS));
        const { x, y, scale, lift, tiltX, tiltY } = inFocus(dx, dy, SITE, GAP);
        const held = heldOf(i);
        <GlassShell
          key={`site-${i}`}
          rect={rectAt(stage.width / 2 + x, this.middle + y, SITE.width, SITE.height)}
          scale={held.up ? HELD.width / SITE.width : scale}
          lift={lift}
          glow={site.light}
          pose={held.turn ?? { tiltX, tiltY }}
          zIndex={held.zIndex ?? Math.round(lift * 10)}
          accessibilityLabel={site.name}
          onTap={touch}
          content={(width, height) => {
            <image src={site.picture} width={width} height={height} objectFit="cover" />;
            // What is not looked at stands back in the dark.
            <view key="dark" position="absolute" left={0} top={0} width={width} height={height} backgroundColor="rgba(6, 6, 12, 0.42)" opacity={1 - lift} />;
          }}
        />;
      }),
      { handlers: this.drag.handlers, putBackLabel: PUT_BACK },
    );
  }
}

/** No two sites side by side are the same. */
const siteOn = (column: number, row: number): Site => siteAt(column * 2 + row * 5);

/** The colour of the sites around a place, each as much as it is near. */
function lightAt(column: number, row: number, which: 'light' | 'tint'): string {
  const left = Math.floor(column);
  const top = Math.floor(row);
  const across = (y: number): string => mixColors(siteOn(left, y)[which], siteOn(left + 1, y)[which], column - left);
  return mixColors(across(top), across(top + 1), row - top);
}
