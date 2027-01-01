import { GlassGauge } from 'glass_kit/src/GlassGauge';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassSpinner } from 'glass_kit/src/GlassSpinner';
import { GlassTable } from 'glass_kit/src/GlassTable';
import { GlassTableColumn, GlassTableSort, sortedRows } from 'glass_kit/src/GlassTableRows';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { SPECIMEN_ROW_GAP, SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height, radius, spacing, type } = GLASS_METRICS;

// --- GlassIcon ---

/**
 * Every icon of the kit's set. It names each `GlassIconName`, so an icon added to the kit does
 * not compile here until it is listed, and the specimen shows the whole set.
 */
const ICONS: Record<GlassIconName, true> = {
  grid: true,
  list: true,
  plus: true,
  minus: true,
  close: true,
  check: true,
  chevronDown: true,
  chevronUp: true,
  chevronLeft: true,
  chevronRight: true,
  arrowDown: true,
  arrowUp: true,
  arrowLeft: true,
  swap: true,
  search: true,
  star: true,
  heart: true,
  bolt: true,
  sparkle: true,
  sun: true,
  moon: true,
  music: true,
  play: true,
  pause: true,
  wifi: true,
  target: true,
  layers: true,
  tools: true,
  page: true,
  layersTwo: true,
  spinner: true,
  refresh: true,
  mail: true,
  shield: true,
  contrast: true,
  smile: true,
  thumbsUp: true,
  flame: true,
  record: true,
  chat: true,
  checklist: true,
  cards: true,
  mic: true,
  waveform: true,
  trash: true,
  warning: true,
  info: true,
  question: true,
  exclamation: true,
  ellipsis: true,
  palette: true,
  cube: true,
  cubeOpen: true,
  folder: true,
  share: true,
  download: true,
  downloadStack: true,
  undo: true,
  redo: true,
  sliders: true,
  printer: true,
  terminal: true,
  lock: true,
  house: true,
  eye: true,
  fan: true,
  document: true,
  send: true,
  chip: true,
  globe: true,
  chevronUpDown: true,
  arrowRight: true,
  arrowsVertical: true,
  arrowToLine: true,
  compress: true,
  spread: true,
  expand: true,
  rewind: true,
  history: true,
  clock: true,
  archive: true,
  money: true,
  book: true,
  building: true,
  cart: true,
  report: true,
  text: true,
  textLines: true,
  copy: true,
  duplicate: true,
  circle: true,
  circleDotted: true,
  oval: true,
  honeycomb: true,
  dial: true,
  antenna: true,
  drop: true,
  eraser: true,
  octagon: true,
  octagonClose: true,
  drive: true,
  eyedropper: true,
  film: true,
  folderPlus: true,
  humidity: true,
  cloudDownload: true,
  phone: true,
  key: true,
  bulb: true,
  spectrum: true,
  lockOpen: true,
  forbidden: true,
  brush: true,
  videoFrame: true,
  path: true,
  ruler: true,
  compass: true,
  scale: true,
  sidebar: true,
  snowflake: true,
  gridSmall: true,
  stop: true,
  thermometer: true,
  tree: true,
  viewfinder: true,
  wind: true,
  wrench: true,
  seal: true,
  shieldCheck: true,
  cursor: true,
  scissors: true,
  rotateCube: true,
  orbit: true,
  selection: true,
  shieldAlert: true,
  gauge: true,
  hare: true,
  tortoise: true,
  person: true,
  personTwo: true,
  personThree: true,
  personCircle: true,
  personPlus: true,
  phoneCall: true,
  phoneDown: true,
  bell: true,
  bookmark: true,
  briefcase: true,
  calendar: true,
  camera: true,
  photo: true,
  video: true,
  link: true,
  paperclip: true,
  pencil: true,
  compose: true,
  clipboard: true,
  flag: true,
  hand: true,
  headphones: true,
  keyboard: true,
  hotspot: true,
  qrcode: true,
  barcode: true,
  gear: true,
  gearSmooth: true,
  creditCard: true,
  tag: true,
  crown: true,
  graduation: true,
  gift: true,
  trophy: true,
  cross: true,
  pill: true,
  airplane: true,
  mast: true,
  bicycle: true,
  bed: true,
  books: true,
  bank: true,
  bus: true,
  car: true,
  chair: true,
  coffee: true,
  fish: true,
  forkKnife: true,
  fryingPan: true,
  lampDesk: true,
  lampTable: true,
  location: true,
  map: true,
  pin: true,
  mountain: true,
  mug: true,
  parking: true,
  paw: true,
  tent: true,
  tram: true,
  truck: true,
  turnSign: true,
  walk: true,
  wineglass: true,
  bag: true,
  basket: true,
  leaf: true,
  ferry: true,
  fuel: true,
  umbrella: true,
  arrowDownRight: true,
  arrowUpRight: true,
  arrowDownLeft: true,
  arrowUpLeft: true,
  backward: true,
  forward: true,
  skipBack: true,
  skipForward: true,
  hourglass: true,
  repeat: true,
  shuffle: true,
  sidebarLeft: true,
  speaker: true,
  speakerLow: true,
  speakerWave: true,
  speakerLoud: true,
  hifi: true,
  disc: true,
  musicList: true,
  waves: true,
  timer: true,
  radio: true,
  filter: true,
  bold: true,
  italic: true,
  underline: true,
  strikethrough: true,
  table: true,
  tray: true,
  trayFull: true,
  wand: true,
  yen: true,
  dollar: true,
  euro: true,
  watch: true,
  sensor: true,
  cloud: true,
  cloudRain: true,
  cloudStorm: true,
  cloudSnow: true,
  cloudSun: true,
  cloudSunRain: true,
  moonStars: true,
  sunHaze: true,
  sunSmall: true,
  sunrise: true,
  sunset: true,
  laptop: true,
  desktop: true,
  tablet: true,
  television: true,
  gamepad: true,
  server: true,
  hammer: true,
  puzzle: true,
  bug: true,
  lifebuoy: true,
  power: true,
  battery: true,
  batteryLow: true,
  bookClosed: true,
  newspaper: true,
  magnet: true,
  capitalAndSmall: true,
  textSize: true,
  alignCenter: true,
  alignRight: true,
  listNumbered: true,
  sync: true,
  percent: true,
  equal: true,
  divide: true,
  triangle: true,
  square: true,
  rectangle: true,
  diamond: true,
  hexagon: true,
  capsule: true,
  exit: true,
  command: true,
  thumbsDown: true,
  handshake: true,
  at: true,
  number: true,
  menu: true,
  chartBar: true,
  chartLine: true,
  chartPie: true,
  recycle: true,
  arrowBranch: true,
  arrowMerge: true,
  squareArrowDown: true,
  documentDownload: true,
  arrowLeftRight: true,
  arrowUpDown: true,
  arrowsMove: true,
  loopRectangle: true,
  turnDownLeft: true,
  turnDownRight: true,
  turnUpLeft: true,
  turnUpRight: true,
  binUpload: true,
  arrowUpToLine: true,
  arrowRightToLine: true,
  arrowLeftToLine: true,
  arrowKeys: true,
  blockArrowLeft: true,
  blockArrowRight: true,
  reply: true,
  replyForward: true,
  triangleLeft: true,
  triangleDown: true,
  triangleUp: true,
  mirrorHorizontal: true,
  forwardTen: true,
  backTen: true,
  rotateLeft: true,
  rotateRight: true,
  chevronDownWide: true,
  chevronUpWide: true,
  code: true,
  chevronsUp: true,
  chevronsDown: true,
  chevronsLeft: true,
  chevronsRight: true,
  braces: true,
  function: true,
  sum: true,
  squareRoot: true,
  plusSlashMinus: true,
  plusMinus: true,
  paragraph: true,
  quoteClose: true,
  quoteOpen: true,
  infinity: true,
  bitcoin: true,
  pound: true,
  textPlus: true,
  textLinesSearch: true,
  blockQuote: true,
  redaction: true,
  wordSpacing: true,
  textBox: true,
  digits: true,
  letters: true,
  textCursor: true,
  dictionary: true,
  textStyles: true,
  indent: true,
  outdent: true,
  listNested: true,
  listStar: true,
  listTriangle: true,
  listFrame: true,
  listBelowFrame: true,
  checklistDone: true,
  backspace: true,
  deleteForward: true,
  squareClose: true,
  escape: true,
  optionKey: true,
  shift: true,
  capsLock: true,
  pencilLine: true,
  pencilTip: true,
  scribble: true,
  scribbleVariable: true,
  signature: true,
  line: true,
  lasso: true,
  crop: true,
  parallelogram: true,
  perspectiveGrid: true,
  aspectRatio: true,
  selectionZoom: true,
  squareOnCircle: true,
  squareDashed: true,
  squareColumns: true,
  squareRows: true,
  squareQuarters: true,
  squareStack: true,
  squareHalf: true,
  linesOverGrid: true,
  circlesFour: true,
  circlesNine: true,
  circlesCross: true,
  circleInset: true,
  circleStriped: true,
  squareDot: true,
  rectangleDashed: true,
  rectanglesTwo: true,
  rectanglesFour: true,
  rectangleInset: true,
  rectanglesOverlap: true,
  rectangleThreeColumns: true,
  rectangleColumns: true,
  rectangleRows: true,
  rectangleStack: true,
  fieldPencil: true,
  textSearch: true,
  rectangleExpand: true,
  documentPicture: true,
  documentSearch: true,
  note: true,
  noteText: true,
  scroll: true,
  menuCard: true,
  appWindow: true,
  windowSplit: true,
  windowOpen: true,
  plusApp: true,
  plusViewfinder: true,
  cameraViewfinder: true,
  locationViewfinder: true,
  qrcodeViewfinder: true,
  barcodeViewfinder: true,
  pipEnter: true,
  pipExit: true,
  filters: true,
  tulip: true,
  pictureFrame: true,
  photoStack: true,
  memories: true,
  playTelevision: true,
  sparkleTelevision: true,
  televisionBox: true,
  eject: true,
  tapeReels: true,
  stageMic: true,
  quarterNotes: true,
  metronome: true,
  pianoKeys: true,
  tuningFork: true,
  guitar: true,
  slidersVertical: true,
  switches: true,
  powerSwitch: true,
  lightSwitch: true,
  burst: true,
  rosette: true,
  sunDust: true,
  axes: true,
  swatches: true,
  masks: true,
  ticket: true,
  popcorn: true,
  playPause: true,
  forwardThirty: true,
  swirl: true,
  pointUp: true,
  pointUpLeft: true,
  pointRight: true,
  pointLeft: true,
  pointDown: true,
  tap: true,
  handRays: true,
  handDraw: true,
  pinch: true,
  handsSparkle: true,
  clap: true,
  cursorRays: true,
  personSpeaking: true,
  peopleSpeaking: true,
  personToPerson: true,
  idCard: true,
  personFrame: true,
  personBackdrop: true,
  lanyard: true,
  figureStanding: true,
  figureTwo: true,
  figureChild: true,
  figureWaving: true,
  figureOpen: true,
  dance: true,
  hiking: true,
  meditation: true,
  yoga: true,
  cyclist: true,
  swimming: true,
  weightlifting: true,
  wheelchair: true,
  adultAndChild: true,
  family: true,
  accessibility: true,
  ear: true,
  hearingAid: true,
  lips: true,
  nose: true,
  mustache: true,
  brain: true,
  mind: true,
  lungs: true,
  eyes: true,
  eyeglasses: true,
  faceMask: true,
  bandage: true,
  pollen: true,
  stethoscope: true,
  syringe: true,
  testTube: true,
  testTubes: true,
  medicalStar: true,
  heartbeat: true,
  signalWave: true,
  healthRecord: true,
  heartBolt: true,
  medal: true,
  peace: true,
  smileDashed: true,
  soccerBall: true,
  basketball: true,
  baseball: true,
  tennisBall: true,
  football: true,
  volleyball: true,
  dumbbell: true,
  gymBag: true,
  sportsCourt: true,
  dice: true,
  club: true,
  spade: true,
  cardDiamond: true,
  teddyBear: true,
  tornado: true,
  tropicalStorm: true,
  hurricane: true,
  cloudFog: true,
  cloudHail: true,
  cloudSleet: true,
  smoke: true,
  rainbow: true,
  thermometerCold: true,
  airQuality: true,
  moonSleep: true,
  sleep: true,
  cloudCarbon: true,
  globeAmericas: true,
  globeEurope: true,
  globeAsia: true,
  globeDesk: true,
  bird: true,
  birdFlying: true,
  cat: true,
  dog: true,
  lizard: true,
  fossil: true,
  carrot: true,
  cake: true,
  takeout: true,
  cone: true,
  bathtub: true,
  shower: true,
  toilet: true,
  sink: true,
  sofa: true,
  oven: true,
  cooktop: true,
  microwave: true,
  refrigerator: true,
  washer: true,
  dryer: true,
  airConditioner: true,
  heater: true,
  outlet: true,
  faucet: true,
  lodge: true,
  doorOpen: true,
  window: true,
  stairs: true,
  beachUmbrella: true,
  tshirt: true,
  shoe: true,
  comb: true,
  vault: true,
  road: true,
  scooter: true,
  moped: true,
  carElectric: true,
  carTwo: true,
  charger: true,
  stroller: true,
  signRight: true,
  storefront: true,
  schoolDesk: true,
  binoculars: true,
  dollarCycle: true,
  cardNumbers: true,
  giftCard: true,
  walletPass: true,
  boltHorizontal: true,
  fireworks: true,
  partyPopper: true,
  balloon: true,
  balloonTwo: true,
  siren: true,
  lampCeiling: true,
  kph: true,
  screwdriver: true,
  spiritLevel: true,
  atom: true,
  flask: true,
  funnel: true,
  zoomIn: true,
  zoomOut: true,
  alarmClock: true,
  deskClock: true,
  megaphone: true,
  chatMiddle: true,
  chatTwoText: true,
  chatTwoAlert: true,
  chatDots: true,
  chatPlus: true,
  chatCheck: true,
  mailOpen: true,
  trayDown: true,
  trayUp: true,
  binClose: true,
  trashUp: true,
  driveInternal: true,
  discDrive: true,
  simCard: true,
  memoryCard: true,
  cable: true,
  plug: true,
  networkNodes: true,
  pointsThree: true,
  wifiAlert: true,
  router: true,
  wavesRight: true,
  wavesLeft: true,
  sensorTag: true,
  batteryBlockBolt: true,
  batteryBlock: true,
  headset: true,
  computerMouse: true,
  shieldCheckered: true,
  keyHorizontal: true,
  lockRotation: true,
  pushpin: true,
  sos: true,
  diamondQuestion: true,
  dropTriangle: true,
  hourglassTop: true,
  hourglassBottom: true,
  flashlight: true,
  flashlightOff: true,
  measureLines: true,
  chartScatter: true,
  chartLineDown: true,
  chartLineFlat: true,
  signalBars: true,
  chartBarHorizontal: true,
  chartAxes: true,
  scopeDot: true,
  gyroscope: true,
  aperture: true,
  suitcaseRolling: true,
  backpack: true,
  bulbBright: true,
  bulbDim: true,
  folderQuestion: true,
  cloudLink: true,
  cloudUpload: true,
  cloudRefresh: true,
  cloudCheck: true,
  cloudAlert: true,
  dialMedium: true,
  dialHigh: true,
  thermometerLow: true,
  thermometerHigh: true,
  alignLeadingEdges: true,
  alignTrailingEdges: true,
  alignMiddles: true,
  alignTopEdges: true,
  alignBottomEdges: true,
  alignCenters: true,
  swipeLeft: true,
  swipeRight: true,
  swipeUp: true,
  swipeDown: true,
  tabletLandscape: true,
  phoneLandscape: true,
  goggles: true,
  setTopBox: true,
  arrowSplit: true,
  squareArrowUpRight: true,
  squareArrowUp: true,
  blockArrowUp: true,
  blockArrowDown: true,
  buttonWide: true,
  buttonTall: true,
  cropRotate: true,
  circleDot: true,
  questionDashed: true,
  rectanglesThree: true,
  framePointer: true,
  rectanglesTallOverlap: true,
  searchSparkle: true,
  rectangleStackSparkle: true,
  gaugeHalf: true,
  gaugeHalfEmpty: true,
  gaugeHalfFull: true,
};

/** Two to a row: the longest names do not fit three to a row on a narrow phone. */
const ICONS_PER_ROW = 2;
const ICON_ROWS: GlassIconName[][] = [];
(Object.keys(ICONS) as GlassIconName[]).forEach((name, index) => {
  if (index % ICONS_PER_ROW === 0) {
    ICON_ROWS.push([]);
  }
  ICON_ROWS[ICON_ROWS.length - 1].push(name);
});

/** Height of a row of the set, and the default size of an icon. */
const ICON_ROW_HEIGHT = height.pill;
const ICON_DEFAULT_SIZE = 20;
const ICON_SIZES = [14, ICON_DEFAULT_SIZE, height.well];

/** The places of a row of the set, of which the last row may leave some empty. */
const ICON_ROW_SLOTS = Array.from({ length: ICONS_PER_ROW }, (_, index) => index);

export const GLASS_ICON_SPECIMEN_HEIGHT =
  ICON_ROWS.length * (ICON_ROW_HEIGHT + spacing.rowGap) + SPECIMEN_ROW_GAP + rowsHeight(height.well, height.well);

/** The whole icon set by name, then one icon at three sizes and in the theme's text colours. */
export class GlassIconSpecimen extends Component {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve();
    const colours = [
      { caption: 'primaryText', color: theme.primaryText },
      { caption: 'accentText', color: theme.accentText },
      { caption: 'destructive', color: theme.destructiveText },
    ];
    ICON_ROWS.forEach(row => {
      <layout flexDirection="row" width="100%" height={ICON_ROW_HEIGHT} marginBottom={spacing.rowGap}>
        {ICON_ROW_SLOTS.forEach(slot => {
          const name = row[slot];
          <layout flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="row" alignItems="center" height={ICON_ROW_HEIGHT}>
            {name !== undefined ? <GlassIcon name={name} size={ICON_DEFAULT_SIZE} color={theme.primaryText} marginRight={spacing.rowGap} /> : undefined}
            {name !== undefined ? (
              <label {...type.caption} value={name} color={theme.secondaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
            ) : undefined}
          </layout>;
        })}
      </layout>;
    });
    <layout height={SPECIMEN_ROW_GAP} />;
    <SpecimenRow height={height.well}>
      {ICON_SIZES.forEach((size, index) => {
        <SpecimenCase
          caption={size === ICON_DEFAULT_SIZE ? `${size} 默认` : `${size}`}
          height={height.well}
          align="flex-start"
          last={index === ICON_SIZES.length - 1}
        >
          <GlassIcon name="sparkle" size={size} color={theme.primaryText} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={height.well} last={true}>
      {colours.forEach((item, index) => {
        <SpecimenCase caption={item.caption} height={height.well} align="flex-start" last={index === colours.length - 1}>
          <GlassIcon name="heart" size={ICON_DEFAULT_SIZE} color={item.color} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
  }
}

// --- GlassPlatter ---

export const GLASS_PLATTER_SPECIMEN_HEIGHT = rowsHeight(height.control);

interface PlatterSpecimenState {
  taps: number;
}

/** The recess: filled, flat until pressed, carrying a colour, and not tappable. */
export class GlassPlatterSpecimen extends StatefulComponent<{}, PlatterSpecimenState> {
  state: PlatterSpecimenState = { taps: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={height.control} last={true}>
      <SpecimenCase caption="默认" height={height.control}>
        <GlassPlatter height={height.control} borderRadius={radius.inset} justifyContent="center" accessibilityLabel="凹陷" onTap={this.onTap}>
          <label {...type.body} value={`${this.state.taps}`} textAlign="center" color={theme.primaryText} />
        </GlassPlatter>
      </SpecimenCase>
      <SpecimenCase caption="flat" height={height.control}>
        <GlassPlatter
          flat={true}
          height={height.control}
          borderRadius={radius.inset}
          justifyContent="center"
          accessibilityLabel="按下才显出的凹陷"
          onTap={this.onTap}
        >
          <label {...type.body} value="按住" textAlign="center" color={theme.primaryText} />
        </GlassPlatter>
      </SpecimenCase>
      <SpecimenCase caption="fillColor" height={height.control}>
        <GlassPlatter
          fillColor={theme.accentWash}
          height={height.control}
          borderRadius={radius.inset}
          justifyContent="center"
          accessibilityLabel="带颜色的凹陷"
          onTap={this.onTap}
        >
          <label {...type.body} value="选中" textAlign="center" color={theme.primaryText} />
        </GlassPlatter>
      </SpecimenCase>
      <SpecimenCase caption="无 onTap" height={height.control} last={true}>
        <GlassPlatter height={height.control} borderRadius={radius.inset} justifyContent="center">
          <label {...type.body} value="静止" textAlign="center" color={theme.secondaryText} />
        </GlassPlatter>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassMenuRow ---

/** The rows that are actions: one of each role, and one centred. */
const ACTION_ROW_COUNT = 7;
const CHOICES = ['选项甲（selected）', '选项乙（selected）'];
const MENU_ROW_COUNT = ACTION_ROW_COUNT + CHOICES.length;

export const GLASS_MENU_ROW_SPECIMEN_HEIGHT = MENU_ROW_COUNT * height.menuRow + (MENU_ROW_COUNT - 1) * spacing.rowGap;

interface MenuRowSpecimenState {
  /** Which of the two single-choice rows is chosen. */
  choice: number;
  taps: number;
}

/** The menu row in each role, out of use, centred, and as the two rows of a single choice. */
export class GlassMenuRowSpecimen extends StatefulComponent<{}, MenuRowSpecimenState> {
  state: MenuRowSpecimenState = { choice: 0, taps: 0 };

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  private readonly choiceHandlers = CHOICES.map((_, index) => () => this.setState({ choice: index }));

  onRender(): void {
    const { choice, taps } = this.state;
    <GlassMenuRow title={`role=normal · 带图标 · 点按 ${taps}`} icon="layers" role="normal" divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="role=accent" icon="sparkle" role="accent" divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="role=destructive" icon="close" role="destructive" divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="role=positive" icon="check" role="positive" divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="role=warning" icon="bolt" role="warning" divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="enabled=false" icon="shield" role="destructive" enabled={false} divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    <GlassMenuRow title="centered" role="normal" centered={true} divided={true} marginBottom={spacing.rowGap} onTap={this.onTap} />;
    CHOICES.forEach((title, index) => {
      const last = index === CHOICES.length - 1;
      <GlassMenuRow
        title={title}
        role="normal"
        selected={choice === index}
        divided={!last}
        marginBottom={last ? 0 : spacing.rowGap}
        onTap={this.choiceHandlers[index]}
      />;
    });
  }
}

// --- GlassGauge ---

const GAUGE_HEIGHT = GLASS_METRICS.bar.gauge;

export const GLASS_GAUGE_SPECIMEN_HEIGHT = rowsHeight(GAUGE_HEIGHT, GAUGE_HEIGHT);

/** The bar empty, part full and full, and in the roles that say how what it measures is going. */
export class GlassGaugeSpecimen extends Component {
  onRender(): void {
    <SpecimenRow height={GAUGE_HEIGHT}>
      <SpecimenCase caption="0：仍见起点" height={GAUGE_HEIGHT}>
        <GlassGauge value={0} />
      </SpecimenCase>
      <SpecimenCase caption="0.45" height={GAUGE_HEIGHT}>
        <GlassGauge value={0.45} accessibilityLabel="目录样品：进度" />
      </SpecimenCase>
      <SpecimenCase caption="1" height={GAUGE_HEIGHT} last={true}>
        <GlassGauge value={1} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={GAUGE_HEIGHT} last={true}>
      <SpecimenCase caption="positive" height={GAUGE_HEIGHT}>
        <GlassGauge value={1} role="positive" />
      </SpecimenCase>
      <SpecimenCase caption="warning" height={GAUGE_HEIGHT}>
        <GlassGauge value={0.8} role="warning" />
      </SpecimenCase>
      <SpecimenCase caption="destructive" height={GAUGE_HEIGHT} last={true}>
        <GlassGauge value={0.95} role="destructive" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassSpinner ---

export const GLASS_SPINNER_SPECIMEN_HEIGHT = rowsHeight(height.pill);

interface SpinnerSpecimenState {
  running: boolean;
}

/** Still until it is asked for: a ring that turns keeps the whole screen drawing. */
export class GlassSpinnerSpecimen extends StatefulComponent<{}, SpinnerSpecimenState> {
  state: SpinnerSpecimenState = { running: false };

  private onToggle = (): void => {
    this.setState({ running: !this.state.running });
  };

  onRender(): void {
    const { running } = this.state;
    <SpecimenRow height={height.pill} last={true}>
      <SpecimenCase caption="用时才渲染" height={height.pill} align="flex-start">
        <GlassPillButton label={running ? '停止' : '开始转动'} onTap={this.onToggle} />
      </SpecimenCase>
      <SpecimenCase caption="默认 · 14" height={height.pill} align="flex-start" last={true}>
        {running ? (
          <layout flexDirection="row" alignItems="center" height={height.pill}>
            <GlassSpinner marginRight={spacing.gap} />
            <GlassSpinner size={14} />
          </layout>
        ) : undefined}
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassTable ---

interface FrameRow {
  id: string;
  name: string;
  gpuMs: number;
  memoryMb: number;
}

const PASS_NAMES = ['壁纸模糊', '玻璃折射', '文字图集', '卡片阴影', '浮层合成', '焦点环'];
const TABLE_ROW_COUNT = 5000;
const TABLE_COLUMNS: GlassTableColumn<FrameRow>[] = [
  { id: 'name', title: '通道', text: row => row.name },
  { id: 'gpu', title: 'GPU', text: row => `${row.gpuMs.toFixed(2)} ms`, width: 72, align: 'end', secondary: true, compare: (a, b) => a.gpuMs - b.gpuMs },
  { id: 'memory', title: '内存', text: row => `${row.memoryMb} MB`, width: 64, align: 'end', secondary: true, compare: (a, b) => a.memoryMb - b.memoryMb },
];
const TABLE_HEIGHT = 260;
const EMPTY_TABLE_HEIGHT = 96;

export const GLASS_TABLE_SPECIMEN_HEIGHT = rowsHeight(TABLE_HEIGHT, EMPTY_TABLE_HEIGHT);

interface TableSpecimenState {
  sort?: GlassTableSort;
  rows: readonly FrameRow[];
  selectedId?: string;
}

/** Five thousand rows, two of whose three columns sort, one row chosen; and a table without rows. */
export class GlassTableSpecimen extends StatefulComponent<{}, TableSpecimenState> {
  private readonly frames: readonly FrameRow[] = Array.from({ length: TABLE_ROW_COUNT }, (_, index) => ({
    id: `${index}`,
    name: `${PASS_NAMES[index % PASS_NAMES.length]} #${index + 1}`,
    // Scattered over the range, the same on every run.
    gpuMs: ((index * 7919) % 1000) / 100,
    memoryMb: 1 + ((index * 104729) % 512),
  }));
  private readonly noFrames: readonly FrameRow[] = [];

  state: TableSpecimenState = { rows: this.frames, selectedId: '2' };

  private onSort = (sort: GlassTableSort): void => {
    this.setState({ sort, rows: sortedRows(this.frames, TABLE_COLUMNS, sort) });
  };

  private onSelect = (selectedId: string): void => {
    this.setState({ selectedId });
  };

  private rowId = (row: FrameRow): string => row.id;

  onRender(): void {
    const { rows, sort, selectedId } = this.state;
    <SpecimenRow height={TABLE_HEIGHT}>
      <SpecimenCase caption={`${TABLE_ROW_COUNT} 行 · 两列可排序 · 可选行`} height={TABLE_HEIGHT} last={true}>
        <GlassTable
          columns={TABLE_COLUMNS}
          rows={rows}
          rowId={this.rowId}
          height={TABLE_HEIGHT}
          sort={sort}
          onSort={this.onSort}
          ascendingLabel="从小到大"
          descendingLabel="从大到小"
          selectedId={selectedId}
          onSelect={this.onSelect}
          accessibilityLabel="目录样品：渲染通道"
        />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={EMPTY_TABLE_HEIGHT} last={true}>
      <SpecimenCase caption="没有行" height={EMPTY_TABLE_HEIGHT} last={true}>
        <GlassTable
          columns={TABLE_COLUMNS}
          rows={this.noFrames}
          rowId={this.rowId}
          height={EMPTY_TABLE_HEIGHT}
          accessibilityLabel="目录样品：空表格"
          emptyMessage="没有通道"
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}
