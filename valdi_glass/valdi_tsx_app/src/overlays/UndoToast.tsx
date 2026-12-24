import { GlassAction } from 'glass_kit/src/GlassAction';
import { GlassToast } from 'glass_kit/src/GlassToast';
import { Component } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

export interface UndoToastViewModel {
  open: boolean;
  message: string;
  /** Whether what the toast reports can be undone; the undo button shows only then. */
  canUndo: boolean;
  /** Distance from the bottom of the screen, which puts the toast above the dock. */
  bottom: number;
  onUndo: () => void;
  /** The toast was swept away. */
  onDismiss: () => void;
}

/** The gallery's toast: the kit's, with an undo action when there is something to undo. */
export class UndoToast extends Component<UndoToastViewModel> {
  private readonly opticsSource = new GalleryOpticsSource(this);

  private readonly undo: GlassAction = { title: '撤销', role: 'accent', onTap: () => this.viewModel.onUndo() };

  onRender(): void {
    const { open, message, canUndo, bottom } = this.viewModel;
    <GlassToast
      open={open}
      onDismiss={this.viewModel.onDismiss}
      message={message || '操作已完成'}
      action={canUndo ? this.undo : undefined}
      bottom={bottom}
      glassMaterial={this.opticsSource.resolve().activeMaterial}
    />;
  }
}
