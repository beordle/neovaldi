import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { Ink } from 'glass_kit/src/GlassEffects.generated';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont } from 'valdi_core/src/SystemFont';
import { TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { Point } from '../liquid/LiquidGeometry';
import { MATERIAL_MARKS } from './materialMarks';
import { MaterialPiece } from './MaterialPiece';
import { BUTTON, MaterialLook } from './Materials';

interface ControlViewModel {
  left: number;
  top: number;
  look: MaterialLook;
  lamp: Point;
}

/** What it gives under a finger: a dent goes in fast and comes out with a bounce. */
const IN = GlassMotion.select;
const OUT = GlassMotion.bouncy;

const pressing = ({ state }: TouchEvent): boolean => state !== TouchEventState.Ended;

/** A button with its word pressed into it. */
export class MaterialButton extends StatefulComponent<ControlViewModel, { pressed: boolean }> {
  state = { pressed: false };

  private onTouch = (event: TouchEvent): void => {
    const pressed = pressing(event);
    if (pressed !== this.state.pressed) {
      animateChange(this, pressed ? IN : OUT, () => this.setState({ pressed }));
    }
  };

  onRender(): void {
    const { left, top, look, lamp } = this.viewModel;
    const { pressed } = this.state;
    <view position="absolute" left={left} top={top} width={BUTTON.width} height={BUTTON.height} accessibilityLabel={`${look.name}按钮，保存`} onTouch={this.onTouch}>
      <MaterialPiece
        width={BUTTON.width}
        height={BUTTON.height}
        kind={look.kind}
        color={look.button}
        radius={BUTTON.height / 2}
        edge={Math.max(look.edge, 7)}
        lift={pressed ? 1.5 : 8}
        pressed={pressed ? 1 : 0}
        image={MATERIAL_MARKS.save}
        marked={look.marked}
        lamp={lamp}
      />
    </view>;
  }
}

export const SWITCH = { width: 80, height: 46 };
const KNOB = 36;
const REST = (SWITCH.height - KNOB) / 2;

/** A switch: a pit in the material, and a knob of it that slides from side to side. */
export class MaterialSwitch extends StatefulComponent<ControlViewModel & { label: string; startsOn?: boolean }, { on: boolean }> {
  state = { on: this.viewModel.startsOn ?? true };

  private onTap = (): void => {
    animateChange(this, GlassMotion.bouncy, () => this.setState({ on: !this.state.on }));
  };

  onRender(): void {
    const { left, top, look, lamp, label } = this.viewModel;
    const { on } = this.state;
    <view position="absolute" left={left} top={top} width={SWITCH.width} height={SWITCH.height} accessibilityLabel={`${label}，${on ? '开' : '关'}`} onTap={this.onTap}>
      <MaterialPiece key="pit" width={SWITCH.width} height={SWITCH.height} kind={look.kind} color={on ? look.on : look.off} radius={SWITCH.height / 2} edge={4} lift={-6} lamp={lamp} />
      <MaterialPiece key="knob" left={on ? SWITCH.width - KNOB - REST : REST} top={REST} width={KNOB} height={KNOB} kind={look.kind} color={look.knob} radius={KNOB / 2} edge={KNOB * 0.36} lift={5} lamp={lamp} />
    </view>;
  }
}

export const TODO_HEIGHT = 44;
const TICK = 30;
/** Seconds the pen takes, and the ink to dry. */
const WRITING = 0.42;
const DRYING = 2.6;
const INK = '#1B2350';

/** Something to do, ticked and struck out with a pen; tapped again, the ink runs back. */
export class InkTodo extends StatefulComponent<{ text: string; width: number; top: number; left: number; lamp: Point; startsDone?: boolean }, { done: boolean; wet: number }> {
  state = { done: this.viewModel.startsDone ?? false, wet: 0 };

  private readonly drying = new GlassTask(this);

  private onTap = (): void => {
    const done = !this.state.done;
    this.drying.cancel();
    if (done) {
      this.setState({ wet: 1 });
    }
    animateChange(this, { duration: done ? WRITING : WRITING / 2 }, () => this.setState({ done }));
    this.drying.after((WRITING + 0.15) * 1000, () => animateChange(this, { duration: DRYING }, () => this.setState({ wet: 0 })));
  };

  onRender(): void {
    const { text, width, top, left, lamp } = this.viewModel;
    const { done, wet } = this.state;
    const pen = { position: 'absolute', color: INK, written: done ? 1 : 0, wet, lightX: lamp.x, lightY: lamp.y, touchEnabled: false } as const;
    <view position="absolute" left={left} top={top} width={width} height={TODO_HEIGHT} accessibilityLabel={`${text}，${done ? '做完了' : '没做'}`} onTap={this.onTap}>
      <view key="box" position="absolute" left={5} top={(TODO_HEIGHT - 20) / 2} width={20} height={20} borderRadius={10} borderWidth={1.5} borderColor="rgba(60, 50, 40, 0.62)" opacity={done ? 0 : 1} touchEnabled={false} />
      <label key="text" position="absolute" left={42} top={0} height={TODO_HEIGHT} value={text} font={systemFont(17)} color="#2B2622" opacity={done ? 0.45 : 1} />
      <Ink key="tick" {...pen} left={0} top={4} width={TICK} height={TICK} stroke="tick" nib={4.4} />
      <Ink key="line" {...pen} left={36} top={9} width={text.length * 17 + 16} height={26} stroke="line" nib={2.6} />
    </view>;
  }
}
