import { announcePlace } from 'glass_kit/src/GlassHostBridge';
import { StatefulComponent } from 'valdi_core/src/Component';
import { CardsScreen } from '../cards/CardsScreen';
import { ConsoleScreen } from '../console/ConsoleScreen';
import { IceScreen } from '../ice/IceScreen';
import { LightScreen } from '../light/LightScreen';
import { LiquidScreen } from '../liquid/LiquidScreen';
import { OpticsScreen } from '../optics/OpticsScreen';
import { PacksScreen } from '../packs/PacksScreen';
import { PlayScreen } from '../play/PlayScreen';
import { MaterialsScreen } from '../materials/MaterialsScreen';
import { SitesScreen } from '../sites/SitesScreen';
import { StickersScreen } from '../stickers/StickersScreen';
import { TreasuresScreen } from '../treasures/TreasuresScreen';
import { isCompactWidth } from '../gallery/LayoutInsets';
import { TahoeGlassApp, TahoeGlassViewModel } from '../TahoeGlassApp';
import { WallScreen } from '../wall/WallScreen';
import { ShowroomName, showroomNamed } from './Showrooms';
import { ShowroomSwitcher } from './ShowroomSwitcher';

/**
 * @ViewModel
 * @ExportModel
 */
export interface ShowroomViewModel {
  /** The screen to begin with, by its name in `Showrooms.ts`; the gallery without one. */
  screen?: string;
  title?: string;
  /** The phone layout or the desktop one; without it the width of the surface decides. */
  compact?: boolean;
  /** The width of the surface, in points. */
  viewportWidth?: number;
  safeAreaTop?: number;
  safeAreaRight?: number;
  safeAreaBottom?: number;
  safeAreaLeft?: number;
  keyboardInset?: number;
  editingFieldBottom?: number;
}

interface ShowroomState {
  screen: ShowroomName;
}

/**
 * The root of the app on every platform: one of its screens, and the way to the others, which is the
 * same on all of them. The screens know nothing of each other.
 *
 * @Component
 * @ExportModel
 */
export class Showroom extends StatefulComponent<ShowroomViewModel, ShowroomState> {
  state: ShowroomState = { screen: '' };

  onCreate(): void {
    this.setState({ screen: showroomNamed(this.viewModel?.screen) });
  }

  private onSelect = (screen: ShowroomName): void => {
    this.setState({ screen });
    announcePlace?.(screen);
  };

  onRender(): void {
    const { screen } = this.state;
    <view width="100%" height="100%">
      {this.renderScreen(screen)}
      <ShowroomSwitcher key="switcher" current={screen} onSelect={this.onSelect} />
    </view>;
  }

  /** What the screens go by. The width is not in it, so that one which changes nothing for them renders none of them. */
  private screenViewModel(): TahoeGlassViewModel {
    const { screen: _screen, viewportWidth, compact, ...host } = this.viewModel ?? {};
    return { ...host, compact: compact ?? isCompactWidth(viewportWidth) };
  }

  private renderScreen(screen: ShowroomName): void {
    const host = this.screenViewModel();
    switch (screen) {
      case '':
        <TahoeGlassApp key="gallery" {...host} />;
        return;
      case 'console':
        <ConsoleScreen key="console" {...host} />;
        return;
      case 'liquid':
        <LiquidScreen key="liquid" {...host} />;
        return;
      case 'play':
        <PlayScreen key="play" {...host} />;
        return;
      case 'ice':
        <IceScreen key="ice" {...host} />;
        return;
      case 'light':
        <LightScreen key="light" {...host} />;
        return;
      case 'optics':
        <OpticsScreen key="optics" {...host} />;
        return;
      case 'packs':
        <PacksScreen key="packs" {...host} />;
        return;
      case 'wall':
        <WallScreen key="wall" {...host} />;
        return;
      case 'sites':
        <SitesScreen key="sites" {...host} />;
        return;
      case 'cards':
        <CardsScreen key="cards" {...host} />;
        return;
      case 'stickers':
        <StickersScreen key="stickers" {...host} />;
        return;
      case 'materials':
        <MaterialsScreen key="materials" {...host} />;
        return;
      case 'treasures':
        <TreasuresScreen key="treasures" {...host} />;
    }
  }
}
