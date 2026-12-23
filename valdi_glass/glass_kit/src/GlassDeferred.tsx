import { StatefulComponent } from 'valdi_core/src/Component';
import { glassInteraction } from './GlassInteraction';

export interface GlassDeferredViewModel {
  /** Height the place has before its content is built, and after: the content with whatever gap follows it. */
  height: number;
  /**
   * How long after the place is created its content is built even if nobody has seen it, in
   * milliseconds; later if the person is touching or scrolling something then. Leave out to
   * build it only when it is first seen.
   */
  buildAfterMs?: number;
  children?: unknown;
}

interface GlassDeferredState {
  built: boolean;
}

/**
 * A place of a known height whose content is built later: the first time the place is visible,
 * or when `buildAfterMs` has passed, whichever is first. The content is built once and kept.
 *
 * Content that is due but not visible is built when the person is doing nothing
 * (`GlassInteraction`), one place a frame: never under a finger or a moving scroll, and never
 * several in a frame after one. Content that scrolls into view is built at once, whatever is
 * going on. A place inside a page that is away is built the same way while the page is away:
 * the work is the same whenever it is done, it is done in moments nobody is using, and a visit
 * then finds the rows built instead of building them under the visitor's first scroll.
 *
 * For a long list, where building every row with the list makes the list late and building a
 * row as it scrolls in makes the scroll pay for it: each row sits in one of these with a
 * `buildAfterMs` a little later than the row before, so the list is there at once with the rows
 * that show, no frame builds more than one of the rest, and a scroll finds them built.
 *
 *     <GlassDeferred key={`row${index}`} height={ROW_HEIGHT} buildAfterMs={500 + index * 20}>
 *       <Row ... />
 *     </GlassDeferred>
 *
 * The place is as wide as the element it is in. Its size does not depend on its content, so the
 * content is laid out apart from what surrounds it. Only a place that still waits for its
 * content asks to be told when it shows; once built it is another element, which does not.
 */
export class GlassDeferred extends StatefulComponent<GlassDeferredViewModel, GlassDeferredState> {
  state: GlassDeferredState = { built: false };

  /** Takes the content back out of the building that waits for the person to be doing nothing. */
  private cancelQueued?: () => void;

  onCreate(): void {
    const { buildAfterMs } = this.viewModel;
    if (buildAfterMs !== undefined) {
      this.setTimeoutDisposable(this.onDue, buildAfterMs);
    }
  }

  onDestroy(): void {
    this.cancelQueued?.();
  }

  private onDue = (): void => {
    if (!this.state.built) {
      this.cancelQueued = glassInteraction.whenIdle(this.build);
    }
  };

  private build = (): void => {
    this.cancelQueued?.();
    this.cancelQueued = undefined;
    if (!this.state.built && !this.isDestroyed()) {
      this.setState({ built: true });
    }
  };

  private onVisibilityChanged = (visible: boolean): void => {
    if (visible) {
      this.build();
    }
  };

  onRender(): void {
    const { height } = this.viewModel;
    if (this.state.built) {
      <layout key="content" width="100%" height={height} lazyLayout={true}>
        <slot />
      </layout>;
    } else {
      // Only a place that still waits for its content asks to be told when it shows. An
      // element that asks is watched for as long as it lives, and each scroll that moves one
      // across the edge of the list is a call into the app; so the built content is in another
      // element.
      <layout key="place" width="100%" height={height} lazyLayout={true} onVisibilityChanged={this.onVisibilityChanged} />;
    }
  }
}
