import { GlassIconName } from './GlassIconOutlines';
import { GlassRole } from './GlassRole';

/**
 * One thing a person can choose in a menu, an action sheet, an alert or a toast: what it is
 * called, what kind of action it is and what choosing it does. The surface it is given to decides
 * how it is drawn: a row, a button, a pill.
 */
export interface GlassAction {
  title: string;
  /** Defaults to `normal`. */
  role?: GlassRole;
  /** Drawn before the title where the surface shows icons. */
  icon?: GlassIconName;
  /** False leaves the action in its place and out of use. Defaults to true. */
  enabled?: boolean;
  onTap: () => void;
}
