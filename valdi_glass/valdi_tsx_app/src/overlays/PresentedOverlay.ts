import { GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassRole } from 'glass_kit/src/GlassRole';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

/** What every overlay is given: whether it is showing, and how to send it away. */
export interface OverlayViewModel {
  open: boolean;
  /** Dismisses the overlay: what a close button and a tap outside it do. */
  onDismiss: () => void;
}

/**
 * Base of the surfaces the gallery floats above the page. Each draws with the theme around it
 * and in the material the visitor chose.
 */
export abstract class PresentedOverlay<ViewModel extends OverlayViewModel> extends Component<ViewModel> {
  protected readonly themeSource = new GlassThemeSource(this);
  protected readonly opticsSource = new GalleryOpticsSource(this);
}

/** A menu row: its title, the theme colour of its text if not the default, and what a tap does. */
export interface MenuRow {
  /** Drawn before the title. */
  icon?: GlassIconName;
  title: string;
  role?: GlassRole;
  onTap: () => void;
}
