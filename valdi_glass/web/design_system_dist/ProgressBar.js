import { __v } from '../valdi_core_shim.mjs';
import { Component } from '../valdi_core_shim.mjs';
import { radii, themeColors, type } from './tokens.js';
/** Cross-platform linear progress indicator with optional status detail. */
export class ProgressBar extends Component {
    onRender() {
        const { id, label, progress, detail, dark } = this.viewModel;
        const c = themeColors(dark);
        const clamped = Math.max(0, Math.min(1, progress));
        __v("view", { accessibilityId: id, accessibilityLabel: `${label}，${Math.round(clamped * 100)}%`, gap: 7 }, () => {
            __v("view", { flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 8 }, () => {
                __v("label", { value: label, font: type.body, color: c.ink, flexGrow: 1, flexShrink: 1 });
                __v("label", { value: detail ?? `${Math.round(clamped * 100)}%`, font: type.detail, color: c.muted });
            });
            __v("view", { width: "100%", height: 6, borderRadius: radii.pill, backgroundColor: c.trackSoft, slowClipping: true }, () => {
                __v("view", { width: `${Math.round(clamped * 100)}%`, height: "100%", borderRadius: radii.pill, backgroundColor: c.accent });
            });
        });
    }
}
