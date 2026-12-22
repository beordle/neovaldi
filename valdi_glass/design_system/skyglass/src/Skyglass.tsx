import { Button } from 'opencraft_design_gallery/src/Button';
import { SegmentedControl } from 'opencraft_design_gallery/src/SegmentedControl';
import { Slider } from 'opencraft_design_gallery/src/Slider';
import { radii, themeColors, type } from 'opencraft_design_gallery/src/tokens';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemSemiboldFont } from 'valdi_core/src/SystemFont';
import {
  Effect, emptyPane, fraction, LabMode, labLayout, labModes, layout, lightClock,
  noEffect, Period, periods, Point, Rect, Scene, stageCenter,
} from './scene';

interface Props {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  reduceMotion?: boolean;
  onSceneChange?: (sceneJson: string) => void;
}

interface State {
  width: number;
  height: number;
  period: Period;
  wind: number;
  playing: boolean;
  refraction: boolean;
  lab: boolean;
  mode: LabMode;
  target: Point;
  pulse: number;
  rippleVisible: boolean;
  split: number;
  light: number;
}

const dark = themeColors(true);
const skyAccent = '#FFE2CC';

function box(rect: Rect) {
  const [left, top, width, height] = rect;
  return { left, top, width, height, position: 'absolute' as const };
}

/** @Component */
export class Skyglass extends StatefulComponent<Props, State> {
  state: State = {
    width: 0, height: 0, period: 'dusk', wind: 12, playing: true, refraction: true,
    lab: false, mode: 'lens', target: stageCenter, pulse: 0, rippleVisible: false, split: 50, light: 50,
  };
  private lastScene = '';

  private layout(state: Readonly<State>) {
    return layout(state.width, state.height, this.viewModel.safeAreaTop ?? 0, this.viewModel.safeAreaBottom ?? 0);
  }

  private publish(state: Readonly<State>) {
    if (!this.viewModel.onSceneChange || state.width <= 0 || state.height <= 0) return;
    const lab = this.labGeometry(state);
    const phase = periods.findIndex(period => period.id === state.period);
    const immediatePhase = state.lab && state.mode === 'time';
    const [x, y] = this.position(state, lab.stage);
    let effect: Effect = noEffect;
    if (state.lab && state.mode === 'lens') effect = [1, x, y, Math.max(24, Math.min(74, lab.stage[3] * 0.24))];
    if (state.lab && state.mode === 'ripple' && state.rippleVisible) effect = [2, x, y, 0];
    if (state.lab && state.mode === 'split') effect = [3, this.divider(state, lab.comparison), 0, 0];
    const scene: Scene = {
      size: [state.width, state.height],
      phase: immediatePhase ? state.light / 50 : phase,
      wind: state.wind,
      playing: state.playing && !this.viewModel.reduceMotion,
      refraction: state.refraction,
      panes: state.lab
        ? [state.mode === 'split' ? lab.comparison : emptyPane, lab.modes, lab.controls]
        : this.layout(state).panes,
      effect,
      pulse: state.pulse,
      immediatePhase,
      reduceMotion: Boolean(this.viewModel.reduceMotion),
    };
    const json = JSON.stringify(scene);
    if (json === this.lastScene) return;
    this.lastScene = json;
    this.viewModel.onSceneChange(json);
  }

  private labGeometry(state: Readonly<State>) {
    return labLayout(state.width, state.height, this.viewModel.safeAreaTop ?? 0, this.viewModel.safeAreaBottom ?? 0);
  }

  private position(state: Readonly<State>, [x, y, width, height]: Rect): Point {
    return [x + state.target[0] * width, y + state.target[1] * height];
  }

  private divider(state: Readonly<State>, [x, , width]: Rect): number {
    return x + width * (0.075 + 0.85 * state.split / 100);
  }

  private touchStage(x: number, y: number, isTap: boolean) {
    const { stage, comparison } = this.labGeometry(this.state);
    const mode = this.state.mode;
    const target: Point = [fraction(x / stage[2]), fraction(y / stage[3])];
    if (mode === 'lens') this.update({ target });
    if (mode === 'ripple' && isTap) this.update({ target, pulse: this.state.pulse + 1, rippleVisible: true });
    if (mode === 'time') this.update({ light: Math.round(target[0] * 100) });
    if (mode === 'split') {
      const ratio = (x + stage[0] - comparison[0]) / comparison[2];
      this.update({ split: Math.round(fraction((ratio - 0.075) / 0.85) * 100) });
    }
  }

  private renderMotionButton() {
    if (this.viewModel.reduceMotion) return;
    <Button id="skyglass-motion" dark variant="quiet" title={this.state.playing ? 'Pause' : 'Play'}
      onPress={() => this.update({ playing: !this.state.playing })} />;
  }

  private renderLab(fallback: string | undefined) {
    const state = this.state;
    const geometry = this.labGeometry(state);
    const mode = labModes.find(item => item.id === state.mode) ?? labModes[0];
    const split = state.mode === 'split';
    const time = state.mode === 'time';
    const adjustable = split || time;
    const [, y, , height] = geometry.comparison;

    <layout width="100%" height="100%">
      <view {...box(geometry.header)} flexDirection="row" gap={8} alignItems="center">
        <label value="Skyglass Lab" color={dark.ink} font={type.section} flexGrow={1} />
        {this.renderMotionButton()}
        <Button id="skyglass-back" dark variant="quiet" title="Sky"
          onPress={() => this.update({ lab: false, rippleVisible: false })} />
      </view>
      <view {...box(geometry.title)} gap={6}>
        <label value={mode.heading} color={dark.ink} font={systemSemiboldFont(state.width < 360 ? 26 : 33)} />
        <label value={mode.hint} color={skyAccent} font={type.detail} numberOfLines={2} />
      </view>
      {split &&
        <view {...box(geometry.comparison)} borderRadius={24} backgroundColor={fallback}>
          <label position="absolute" left={13} top={17} value="Frosted" color={dark.ink} font={type.detail} />
          <label position="absolute" right={13} top={17} value="Refracted" color={dark.ink} font={type.detail} />
        </view>}
      {split &&
        <view {...box([this.divider(state, geometry.comparison), y + 5, 1, height - 10])}
          backgroundColor={skyAccent} />}
      {split &&
        <view {...box([this.divider(state, geometry.comparison) - 13, y + height / 2 - 13, 26, 26])}
          alignItems="center" justifyContent="center" borderRadius={13} backgroundColor={skyAccent}>
          <label value="↔" color="#22203C" font={type.detail} />
        </view>}
      <view {...box(geometry.stage)} accessibilityId="skyglass-lab-stage"
        onTap={event => this.touchStage(event.x, event.y, true)}
        onDrag={state.mode === 'ripple' ? undefined : event => this.touchStage(event.x, event.y, false)} />
      <view {...box(geometry.modes)} padding={4} justifyContent="center" borderRadius={radii.pill} backgroundColor={fallback}>
        <SegmentedControl id="skyglass-lab-modes" label="Experiment" dark value={state.mode} options={labModes}
          onChange={id => {
            const next = labModes.find(option => option.id === id);
            if (next && next.id !== state.mode) this.update({ mode: next.id, target: stageCenter, rippleVisible: false });
          }} />
      </view>
      <view {...box(geometry.controls)} paddingLeft={13} paddingRight={9} gap={9} flexDirection="row"
        alignItems="center" borderRadius={radii.pill} backgroundColor={fallback}>
        {adjustable ?
          <layout flexDirection="row" flexGrow={1} alignItems="center" gap={10}>
            <label value={time ? 'Light' : 'Divider'} font={type.detail} color={dark.ink} />
            <layout flexGrow={1} flexBasis={0} minWidth={0}>
              <Slider id="skyglass-lab-slider" label={time ? 'Scrub time' : 'Glass divider'} value={time ? state.light : state.split}
                dark min={0} max={100} step={1} onChange={value => this.update(time ? { light: value } : { split: value })} />
            </layout>
            <label value={time ? lightClock(state.light / 50) : `${state.split}%`} color={skyAccent} font={type.detail} width={42} />
          </layout>
          : <layout flexDirection="row" flexGrow={1} alignItems="center" gap={8}>
            <label value={state.mode === 'lens' ? '1.45× magnification' : 'Tap to place a wave'} color={skyAccent} font={type.detail} flexGrow={1} />
            <Button id="skyglass-lab-action" dark variant="quiet" title={state.mode === 'lens' ? 'Center' : 'Pulse'}
              onPress={() => this.update(state.mode === 'ripple'
                ? { target: stageCenter, pulse: state.pulse + 1, rippleVisible: true } : { target: stageCenter })} />
          </layout>}
      </view>
    </layout>;
  }

  private update(next: Partial<State>) {
    const state = { ...this.state, ...next };
    this.setState(next);
    this.publish(state);
  }

  onViewModelUpdate(): void {
    this.publish(this.state);
  }

  onRender(): void {
    const state = this.state;
    const period = periods.find(item => item.id === state.period) ?? periods[1];
    const geometry = this.layout(state);
    const [conditions, time, wind] = geometry.panes;
    const fallback = this.viewModel.onSceneChange ? undefined : dark.recessed;

    <view width="100%" height="100%"
      backgroundColor={this.viewModel.onSceneChange ? undefined : '#22203C'}
      onLayout={({ width, height }) => {
        if (width !== this.state.width || height !== this.state.height) this.update({ width, height });
      }}>
      {state.width > 0 && state.height > 0 && (state.lab
        ? this.renderLab(fallback)
        : <layout width="100%" height="100%">
          <view {...box(geometry.header)} flexDirection="row" gap={8} alignItems="center">
            <label value="Skyglass" color={dark.ink} font={type.section} flexGrow={1} />
            <Button id="skyglass-refraction" dark variant="quiet" title={state.refraction ? 'Rim on' : 'Rim off'}
              onPress={() => this.update({ refraction: !this.state.refraction })} />
            {this.renderMotionButton()}
            <Button id="skyglass-lab" dark variant="quiet" title="Lab" onPress={() => this.update({ lab: true })} />
          </view>
          <view {...box(geometry.title)} gap={6}>
            <label value={`SAN FRANCISCO · ${period.time}`} color={skyAccent} font={type.detail} />
            <label value={period.heading} color={dark.ink} font={systemSemiboldFont(state.width < 360 ? 39 : 48)} />
          </view>
          <view {...box(conditions)} padding={18} borderRadius={radii.group} gap={14} backgroundColor={fallback}>
            <label value="Sky conditions" color={dark.ink} font={type.section} />
            <view flexDirection="row" gap={8}>
              {[
                ['Temperature', period.temperature], ['Cloud cover', period.clouds], ['Wind', `${state.wind} km/h`],
              ].map(([label, value]) =>
                <view key={label} flexGrow={1} flexBasis={0} minWidth={0} gap={5}>
                  <label value={value} color={dark.ink} font={type.section} />
                  <label value={label} color={skyAccent} font={type.detail} />
                </view>
              )}
            </view>
          </view>
          <view {...box(time)} padding={4} justifyContent="center" borderRadius={radii.pill} backgroundColor={fallback}>
            <SegmentedControl id="skyglass-time" label="Time of day" dark value={state.period} options={periods}
              onChange={id => {
                const selected = periods.find(option => option.id === id);
                if (selected) this.update({ period: selected.id });
              }} />
          </view>
          <view {...box(wind)} flexDirection="row" alignItems="center" gap={12} padding={14}
            borderRadius={radii.pill} backgroundColor={fallback}>
            <label value="Wind" color={dark.ink} font={type.detail} />
            <layout flexGrow={1} flexBasis={0} minWidth={0}>
              <Slider id="skyglass-wind" label="Wind speed" dark value={state.wind} min={0} max={36} step={1}
                onChange={value => this.update({ wind: value })} />
            </layout>
            <label value={String(state.wind)} color={skyAccent} font={type.detail} width={22} textAlign="right" />
          </view>
        </layout>)}
    </view>;
  }
}
