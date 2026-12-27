import { GlassCoverFlow } from 'glass_kit/src/GlassCoverFlow';
import { computeCoverFlowLayout, GlassCoverFlowItem } from 'glass_kit/src/GlassCoverFlowMath';
import { GlassGeometryNamespace, MatchedAnchor } from 'glass_kit/src/GlassMatchedGeometry';
import { GlassMatchedPortal, MatchedPortalFrame } from 'glass_kit/src/GlassMatchedPortal';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPickUp } from 'glass_kit/src/GlassPickUp';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPopover } from 'glass_kit/src/GlassPopover';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { SAMPLE_PICTURES } from '../../theme/samplePictures';
import { SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height, radius, spacing, space } = GLASS_METRICS;

interface MeasuredState {
  /** Width of the specimen; 0 until it has been laid out. */
  width: number;
}

// --- GlassCoverFlow ---

const COVERS: readonly GlassCoverFlowItem[] = [
  { id: 'tide', title: '潮汐', subtitle: '海边的四个早晨', badge: '新' },
  { id: 'ember', title: '余烬', subtitle: '炉火与弦乐' },
  { id: 'moss', title: '苔', subtitle: '雨后林地' },
  { id: 'orbit', title: '轨道', subtitle: '夜航' },
];
const COVER = { cardWidth: space(44), cardAspectRatio: 1.12 };
/** What the cover flow keeps around its covers, and its page dots. */
const COVER_ROOM = 34 + 22;
const COVER_FLOW_HEIGHT = computeCoverFlowLayout(0, COVER).cardHeight + COVER_ROOM;

export const GLASS_COVER_FLOW_SPECIMEN_HEIGHT = rowsHeight(COVER_FLOW_HEIGHT);

/** Covers without pictures, which draws the kit's own artwork in the palette of each id. */
export class GlassCoverFlowSpecimen extends StatefulComponent<{}, MeasuredState> {
  state: MeasuredState = { width: 0 };

  private onLayout = ({ width }: ElementFrame): void => {
    if (width !== this.state.width) {
      this.setState({ width });
    }
  };

  onRender(): void {
    const { width } = this.state;
    <SpecimenRow height={COVER_FLOW_HEIGHT} last={true}>
      <SpecimenCase caption="左右翻 · 不给 imageSrc 时画唱片" height={COVER_FLOW_HEIGHT} last={true}>
        <view width="100%" height={COVER_FLOW_HEIGHT} onLayout={this.onLayout}>
          {width > 0 ? <GlassCoverFlow items={COVERS} viewportWidth={width} {...COVER} showAmbientMesh={false} /> : undefined}
        </view>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPickUp ---

const PICTURES = SAMPLE_PICTURES.slice(0, 4);
const PICTURE = space(16);
const PICK_UP_HEIGHT = space(44);

export const GLASS_PICK_UP_SPECIMEN_HEIGHT = rowsHeight(PICK_UP_HEIGHT);

interface PickUpSpecimenState extends MeasuredState {
  picked?: number;
}

/** Four pictures side by side: a tap takes one up, a drag turns it, and another tap puts it back. */
export class GlassPickUpSpecimen extends StatefulComponent<{}, PickUpSpecimenState> {
  state: PickUpSpecimenState = { width: 0 };

  private onLayout = ({ width }: ElementFrame): void => {
    if (width !== this.state.width) {
      this.setState({ width });
    }
  };
  private onPutBack = (): void => this.setState({ picked: undefined });

  onRender(): void {
    const { width, picked } = this.state;
    const step = width / PICTURES.length;
    <SpecimenRow height={PICK_UP_HEIGHT} last={true}>
      <SpecimenCase caption="点一张拿起来，拖着转，再点一下放回去" height={PICK_UP_HEIGHT} last={true}>
        <view width="100%" height={PICK_UP_HEIGHT} borderRadius={radius.card} slowClipping onLayout={this.onLayout}>
          <GlassPickUp
            picked={picked}
            onPutBack={this.onPutBack}
            putBackLabel="放回原处"
            render={held =>
              PICTURES.forEach(({ url }, i) => {
                const { up, zIndex, turn } = held(i);
                <view
                  key={`picture-${i}`}
                  position="absolute"
                  left={(up ? width : step * (i * 2 + 1)) / 2 - PICTURE / 2}
                  top={(PICK_UP_HEIGHT - PICTURE) / 2}
                  width={PICTURE}
                  height={PICTURE}
                  scaleX={up ? 2.2 : 1}
                  scaleY={up ? 2.2 : 1}
                  zIndex={zIndex}
                  accessibilityLabel={`拿起第 ${i + 1} 张`}
                  onTap={() => this.setState({ picked: i })}
                >
                  <OpticalView {...(turn ?? { tiltX: 0, tiltY: 0 })} width={PICTURE} height={PICTURE} borderRadius={radius.inset} clipToBounds touchEnabled={false}>
                    <image src={url} width={PICTURE} height={PICTURE} objectFit="cover" />
                  </OpticalView>
                </view>;
              })
            }
          />
        </view>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPopover ---

const POPOVER_WIDTH = space(48);
const POPOVER_ROOM = space(36);
const POPOVER_HEIGHT = height.control + spacing.gap + POPOVER_ROOM;

export const GLASS_POPOVER_SPECIMEN_HEIGHT = rowsHeight(POPOVER_HEIGHT);

interface PopoverSpecimenState {
  open: boolean;
  more: boolean;
}

/** A popover over its button, with a second page behind one of its rows. */
export class GlassPopoverSpecimen extends StatefulComponent<{}, PopoverSpecimenState> {
  state: PopoverSpecimenState = { open: false, more: false };

  private onToggle = (): void => {
    this.setState({ open: !this.state.open });
  };
  private onMore = (): void => {
    this.setState({ more: true });
  };
  private onBack = (): void => {
    this.setState({ more: false });
  };
  private onDone = (): void => {
    this.setState({ open: false });
  };
  private onClosed = (): void => {
    this.setState({ more: false });
  };

  onRender(): void {
    const { open, more } = this.state;
    <SpecimenRow height={POPOVER_HEIGHT} last={true}>
      <SpecimenCase caption="bottom-left · pageKey 换页，外壳不动" height={POPOVER_HEIGHT} last={true}>
        <view width="100%" height={POPOVER_HEIGHT}>
          <layout position="absolute" left={0} bottom={0}>
            <GlassPillButton label={open ? '收起' : '打开气泡'} height={height.control} onTap={this.onToggle} />
          </layout>
          <layout position="absolute" left={0} bottom={height.control + spacing.gap}>
            <GlassPopover
              open={open}
              width={POPOVER_WIDTH}
              pageKey={more ? 'more' : 'first'}
              pageDirection={more ? 1 : -1}
              onClosed={this.onClosed}
            >
              <layout padding={spacing.rowGap}>
                {more ? (
                  <GlassMenuRow key="back" title="返回" icon="chevronLeft" onTap={this.onBack} />
                ) : (
                  <GlassMenuRow key="more" title="更多" icon="layers" onTap={this.onMore} />
                )}
                <GlassMenuRow key="done" title="完成" icon="check" onTap={this.onDone} />
              </layout>
            </GlassPopover>
          </layout>
        </view>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassMatchedPortal ---

const TILE = 'tile';
const SMALL = height.control;
const LARGE = space(24);

export const GLASS_MATCHED_PORTAL_SPECIMEN_HEIGHT = rowsHeight(LARGE);

interface PortalSpecimenState extends MeasuredState {
  away: boolean;
}

/** One tile with two places, a small and a large: a tap flies it to the other, and a second one on the way turns it round. */
export class GlassMatchedPortalSpecimen extends StatefulComponent<{}, PortalSpecimenState> {
  state: PortalSpecimenState = { width: 0, away: false };

  private readonly places = new GlassGeometryNamespace();
  /** Where the tile was last drawn on its way. */
  private flown?: MatchedAnchor;

  onCreate(): void {
    this.registerDisposable(this.places.subscribe(() => this.scheduleShown()));
  }

  /** The tile itself shows again when its flight has ended. */
  private scheduleShown(): void {
    if (!this.isDestroyed()) {
      this.setState({ away: this.state.away });
    }
  }

  private placeOf(away: boolean): MatchedAnchor {
    return away
      ? { x: this.state.width - LARGE, y: 0, width: LARGE, height: LARGE, radius: radius.card }
      : { x: 0, y: (LARGE - SMALL) / 2, width: SMALL, height: SMALL, radius: radius.inset };
  }

  private onLayout = ({ width }: ElementFrame): void => {
    if (width !== this.state.width) {
      this.setState({ width });
      this.places.reportAnchor(TILE, this.placeOf(this.state.away));
    }
  };
  private onFly = (): void => {
    const { away } = this.state;
    const from = this.places.isInFlight(TILE) && this.flown !== undefined ? this.flown : this.placeOf(away);
    this.setState({ away: !away });
    this.places.reportAnchor(TILE, this.placeOf(!away));
    this.places.launch({ id: TILE, from, payload: undefined });
  };
  private renderFlight = ({ rect }: MatchedPortalFrame): void => {
    this.flown = rect;
    this.renderTile(rect, true);
  };

  private renderTile({ x, y, width, height: tall, radius: corner }: MatchedAnchor, shown: boolean): void {
    <LiquidGlass
      {...GlassMaterials.chrome}
      key="tile"
      position="absolute"
      left={x}
      top={y}
      width={width}
      height={tall}
      borderRadius={corner}
      opacity={shown ? 1 : 0}
      touchEnabled={false}
    />;
  }

  onRender(): void {
    const { width, away } = this.state;
    <SpecimenRow height={LARGE} last={true}>
      <SpecimenCase caption="点一下：同一块玻璃飞到另一处" height={LARGE} last={true}>
        <GlassPressable width="100%" height={LARGE} accessibilityLabel="让玻璃飞到另一处" onTap={this.onFly}>
          <view width="100%" height={LARGE} onLayout={this.onLayout}>
            {width > 0 ? this.renderTile(this.placeOf(away), !this.places.isInFlight(TILE)) : undefined}
            <GlassMatchedPortal namespace={this.places} renderFlight={this.renderFlight} />
          </view>
        </GlassPressable>
      </SpecimenCase>
    </SpecimenRow>;
  }
}
