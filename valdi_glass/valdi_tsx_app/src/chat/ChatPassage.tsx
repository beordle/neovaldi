import { DragGesture, DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { Component } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';

/** What is told of a passage pulled out of the page. Travel is measured on screen. */
export interface PassagePulls {
  onPick: (key: string) => void;
  onPullBegin: (key: string) => void;
  onPullMove: (key: string, sample: DragSample) => void;
  onPullEnd: (key: string, release: DragRelease) => void;
}

export interface ChatPassageViewModel {
  passageKey: string;
  title: string;
  /** Marked as the one being read. */
  read: boolean;
  mark: string;
  marginBottom: number;
  pulls?: PassagePulls;
  onLayout: (frame: ElementFrame) => void;
}

/**
 * A titled part of a card. A finger that sets off sideways pulls it out of the page; one that
 * sets off up or down scrolls the page as anywhere else.
 */
export class ChatPassage extends Component<ChatPassageViewModel> {
  private readonly pull = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    enabled: () => this.viewModel.pulls !== undefined,
    onBegin: () => this.viewModel.pulls?.onPullBegin(this.viewModel.passageKey),
    onMove: sample => this.viewModel.pulls?.onPullMove(this.viewModel.passageKey, sample),
    onEnd: release => this.viewModel.pulls?.onPullEnd(this.viewModel.passageKey, release),
  });

  private onTap = (): void => this.viewModel.pulls?.onPick(this.viewModel.passageKey);

  onRender(): void {
    const { title, read, mark, marginBottom, pulls, onLayout } = this.viewModel;
    const handlers = pulls === undefined ? {} : this.pull.handlers;
    <view
      flexDirection="row"
      width="100%"
      marginBottom={marginBottom}
      onLayout={onLayout}
      accessibilityLabel={pulls === undefined ? undefined : `段落 ${title}`}
      onTap={pulls === undefined ? undefined : this.onTap}
      {...handlers}
    >
      <view
        position="absolute"
        left={-6}
        top={2}
        bottom={2}
        width={3}
        borderRadius={1.5}
        backgroundColor={mark}
        opacity={read ? 1 : 0}
        touchEnabled={false}
      />
      <slot />
    </view>;
  }
}
