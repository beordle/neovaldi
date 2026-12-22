import { Component } from 'valdi_core/src/Component';
import { radii, themeColors, type } from './tokens';

type Props = {
  id?: string;
  label: string;
  progress: number;
  detail?: string;
  dark?: boolean;
};

/** Cross-platform linear progress indicator with optional status detail. */
export class ProgressBar extends Component<Props> {
  onRender(): void {
    const { id, label, progress, detail, dark } = this.viewModel;
    const c = themeColors(dark);
    const clamped = Math.max(0, Math.min(1, progress));
    <view accessibilityId={id} accessibilityLabel={`${label}，${Math.round(clamped * 100)}%`} gap={7}>
      <view flexDirection="row" alignItems="center" justifyContent="space-between" gap={8}>
        <label value={label} font={type.body} color={c.ink} flexGrow={1} flexShrink={1} />
        <label value={detail ?? `${Math.round(clamped * 100)}%`} font={type.detail} color={c.muted} />
      </view>
      <view width="100%" height={6} borderRadius={radii.pill} backgroundColor={c.trackSoft} slowClipping={true}>
        <view width={`${Math.round(clamped * 100)}%`} height="100%" borderRadius={radii.pill}
          backgroundColor={c.accent} />
      </view>
    </view>;
  }
}
