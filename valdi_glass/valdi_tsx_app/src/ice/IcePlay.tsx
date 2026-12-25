import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassSlider } from 'glass_kit/src/GlassSlider';
import { canPickPicture, pickPicture } from 'glass_kit/src/GlassSourceColor';
import { IceSheet, LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { MARGIN } from '../liquid/LiquidGeometry';
import { SAMPLE_PICTURES } from '../theme/samplePictures';
import { AuroraSky } from './AuroraSky';

/** What is under the ice. */
export type Backdrop = 'gradient' | 'poster' | 'aurora' | 'picture';

export interface IcePlayViewModel extends LiquidDropsViewModel {
  backdrop: Backdrop;
}

interface IcePlayState {
  frozen: number;
  picture?: string;
}

const PANEL = 118;

/** A background, and a sheet of ice that grows over it. */
export class IcePlay extends StatefulComponent<IcePlayViewModel, IcePlayState> {
  state: IcePlayState = { frozen: 0 };

  private readonly choosing = new GlassTask(this);

  onCreate(): void {
    this.choosing.after(350, () => this.freeze(1));
  }

  private freeze(frozen: number): void {
    animateChange(this, { duration: 2.4 * this.viewModel.slowness }, () => this.setState({ frozen }));
  }

  private onFrozen = (frozen: number): void => this.setState({ frozen });
  private onToggle = (): void => this.freeze(this.state.frozen > 0.5 ? 0 : 1);
  private onPick = (): void => {
    let url: string | undefined;
    this.choosing.wait(
      done =>
        pickPicture(picked => {
          url = picked;
          done();
        }),
      () => {
        if (url !== undefined) {
          this.setState({ picture: url });
        }
      },
    );
  };

  private renderBackdrop(left: number, width: number, height: number): void {
    const { backdrop, slowness } = this.viewModel;
    const whole = { position: 'absolute', left, top: 0, width, height } as const;
    switch (backdrop) {
      case 'poster':
        <OpticalView key="poster" compositorLayer="background" {...whole} backgroundColor="#F4EBDD">
          <view position="absolute" left={width / 2 - 190} top={170} width={250} height={250} borderRadius={125} backgroundColor="#E2492F" />
          <view position="absolute" left={width / 2 + 10} top={330} width={190} height={190} borderRadius={28} backgroundColor="#1F4FD8" />
          <view position="absolute" left={width / 2 - 170} top={470} width={150} height={150} borderRadius={75} backgroundColor="#F2B632" />
          <label position="absolute" left={width / 2 - 170} top={210} value="背景 A" font={systemBoldFont(76)} color="#16181D" />
          <label position="absolute" left={width / 2 - 168} top={430} value="字和图形都还在，" font={systemBoldFont(30)} color="#16181D" />
          <label position="absolute" left={width / 2 - 168} top={474} value="只是隔着一层冰。" font={systemBoldFont(30)} color="#16181D" />
        </OpticalView>;
        return;
      case 'aurora':
        <OpticalView
          key="night"
          compositorLayer="background"
          {...whole}
          backgroundColor="#050A1C"
          backgroundColorEnd="#0B2A3A"
          gradAngle={180}
        />;
        <AuroraSky key={`sky-${slowness}`} left={left} width={width} height={height} slowness={slowness} />;
        return;
      case 'picture':
        <OpticalView key="picture" compositorLayer="background" {...whole}>
          <image src={this.state.picture ?? SAMPLE_PICTURES[0].url} width="100%" height="100%" objectFit="cover" />
        </OpticalView>;
        return;
      case 'gradient':
        // The stage's own wallpaper.
        return;
    }
  }

  onRender(): void {
    const { stage, palette, backdrop } = this.viewModel;
    const { frozen } = this.state;
    const outset = stage.outset ?? 0;
    const width = stage.width + outset * 2;
    this.renderBackdrop(-outset, width, stage.height);
    <IceSheet key="ice" position="absolute" left={-outset} top={0} width={width} height={stage.height} frozen={frozen} />;
    <LiquidGlass
      key="panel"
      compositorLayer="content"
      position="absolute"
      left={MARGIN}
      top={stage.height - Math.max(24, stage.bottomInset) - PANEL}
      width={stage.width - MARGIN * 2}
      height={PANEL}
      borderRadius={30}
      glassTint={palette.theme.panelTint}
      padding={18}
    >
      <layout flexDirection="row" alignItems="center" justifyContent="space-between" width="100%">
        <label value="结冰" font={systemBoldFont(16)} color={palette.ink} />
        <layout flexDirection="row">
          {backdrop === 'picture' && canPickPicture() ? this.renderPick() : undefined}
          <layout width={84}>
            <GlassButton label={frozen > 0.5 ? '化开' : '冻上'} height={38} onTap={this.onToggle} />
          </layout>
        </layout>
      </layout>
      <layout width="100%" marginTop={12}>
        <GlassSlider value={frozen} onChange={this.onFrozen} accessibilityLabel="结冰程度" />
      </layout>
    </LiquidGlass>;
  }

  private renderPick(): void {
    <layout width={124} marginRight={8}>
      <GlassButton label="换成我的图" height={38} onTap={this.onPick} />
    </layout>;
  }
}
