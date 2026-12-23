import { StatefulComponent } from 'valdi_core/src/Component';

export interface GlassDeferredViewModel {
  /** Height the place has before its content is built, and after: the content with whatever gap follows it. */
  height: number;
  /**
   * How long after the place is created its content is built even if nobody has seen it, in
   * milliseconds. Leave out to build it only when it is first seen.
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
 * content is laid out apart from what surrounds it.
 */
export class GlassDeferred extends StatefulComponent<GlassDeferredViewModel, GlassDeferredState> {
  state: GlassDeferredState = { built: false };

  onCreate(): void {
    const { buildAfterMs } = this.viewModel;
    if (buildAfterMs !== undefined) {
      this.setTimeoutDisposable(this.build, buildAfterMs);
    }
  }

  private build = (): void => {
    if (!this.state.built) {
      this.setState({ built: true });
    }
  };

  private onVisibilityChanged = (visible: boolean): void => {
    if (visible) {
      this.build();
    }
  };

  private renderContent(): void {
    if (this.state.built) {
      <slot />;
    }
  }

  onRender(): void {
    <layout
      width="100%"
      height={this.viewModel.height}
      lazyLayout={true}
      onVisibilityChanged={this.onVisibilityChanged}
    >
      {this.renderContent()}
    </layout>;
  }
}
