import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MARGIN } from '../liquid/LiquidGeometry';
import { LAMP_START, LampPlay, LampPlayState } from './LampPlay';
import { InkTodo, MaterialButton, MaterialSwitch, SWITCH, TODO_HEIGHT } from './MaterialControls';
import { MaterialPiece } from './MaterialPiece';
import { BUTTON, MATERIALS } from './Materials';
import { TODOS } from './OneMaterialPlay';

interface TogetherState extends LampPlayState {
  liked: boolean;
}

const GAP = 16;
const HEART = 74;

/** A page of an app made of them: every material does what it is best at, and one lamp holds them together. */
export class TogetherPlay extends LampPlay<TogetherState> {
  state: TogetherState = { ...LAMP_START, liked: false };

  private onLike = (): void => {
    animateChange(this, GlassMotion.bouncy, () => this.setState({ liked: !this.state.liked }));
  };

  protected renderThings(): void {
    const { stage } = this.viewModel;
    const { lamp, liked } = this.state;
    const width = stage.width - MARGIN * 2;
    const half = (width - GAP) / 2;
    const room = stage.height - stage.top - Math.max(16, stage.bottomInset) - GAP * 3;
    // Never so high that they are mostly empty.
    const list = Math.min(Math.max(room * 0.36, TODO_HEIGHT * 3 + 48), 220);
    const rest = Math.min((room - list) / 2, 172);
    const second = stage.top + GAP + list + GAP;
    const third = second + rest + GAP;
    const { cotton, ceramic, velvet, rubber, leather, metal } = MATERIALS;

    <layout key="list" position="absolute" left={MARGIN} top={stage.top + GAP} width={width} height={list}>
      <MaterialPiece key="sheet" width={width} height={list} kind="cotton" color={cotton.card} radius={24} edge={6} lift={7} lamp={lamp} />
      <label key="title" position="absolute" left={26} top={18} value="今天" font={systemBoldFont(18)} color="#2B2622" />
      {TODOS.forEach((text, i) => {
        <InkTodo key={text} text={text} left={22} top={list - 14 - (TODOS.length - i) * TODO_HEIGHT} width={width - 44} lamp={lamp} startsDone={i === 0} />;
      })}
    </layout>;

    <layout key="focus" position="absolute" left={MARGIN} top={second} width={half} height={rest}>
      <MaterialPiece key="tile" width={half} height={rest} kind="ceramic" color={ceramic.card} radius={26} edge={9} lift={8} lamp={lamp} />
      <label key="title" position="absolute" left={20} top={20} value="专注" font={systemBoldFont(18)} color="#12302A" />
      <label key="note" position="absolute" left={20} top={45} value="到早上 8:00" font={systemFont(13)} color="rgba(18, 48, 42, 0.78)" />
      <MaterialSwitch key="switch" left={half - SWITCH.width - 18} top={rest - SWITCH.height - 18} look={ceramic} lamp={lamp} label="专注" startsOn={false} />
    </layout>;

    <layout key="like" position="absolute" left={MARGIN + half + GAP} top={second} width={half} height={rest}>
      <MaterialPiece key="tile" width={half} height={rest} kind="velvet" color={velvet.card} radius={26} edge={11} lift={8} lamp={lamp} />
      <view key="heart" position="absolute" left={(half - HEART) / 2} top={(rest - HEART) / 2} width={HEART} height={HEART} accessibilityLabel={liked ? '喜欢了' : '喜欢'} onTap={this.onLike}>
        <MaterialPiece width={HEART} height={HEART} kind="rubber" color={liked ? rubber.card : '#F3D9D4'} radius={HEART / 2} edge={HEART * 0.42} lift={liked ? 5 : 11} lamp={lamp} />
        <label position="absolute" left={0} top={0} width={HEART} height={HEART} textAlign="center" value="♥" font={systemFont(30)} color={liked ? '#FFFFFF' : '#C98A8A'} />
      </view>
    </layout>;

    <layout key="wallet" position="absolute" left={MARGIN} top={third} width={width} height={rest}>
      <MaterialPiece key="tile" width={width} height={rest} kind="leather" color={leather.card} radius={24} edge={5} stitched lift={9} lamp={lamp} />
      <label key="title" position="absolute" left={28} top={26} value="旅行手账" font={systemBoldFont(20)} color="#F0D9BE" />
      <label key="note" position="absolute" left={28} top={54} value="12 篇 · 上次写到海边" font={systemFont(13)} color="rgba(240, 217, 190, 0.8)" />
      <MaterialButton key="save" left={width - BUTTON.width - 28} top={rest - BUTTON.height - 26} look={metal} lamp={lamp} />
    </layout>;
  }
}
