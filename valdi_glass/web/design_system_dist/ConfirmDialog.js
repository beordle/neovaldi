import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { Device } from '../valdi_core_shim.mjs';
import { Button } from './Button.js';
import { GlassPanel } from './GlassPanel.js';
import { elevation, motion, radii, themeColors, type } from './tokens.js';
/** Cross-platform iOS-style modal confirmation dialog with Liquid Glass surface and entrance animation. */
export class ConfirmDialog extends StatefulComponent {
    state = { entered: false };
    onCreate() {
        setTimeout(() => {
            if (this.isDestroyed())
                return;
            this.animate({ ...motion.overlay, curve: AnimationCurve.EaseOut }, () => {
                this.setState({ entered: true });
            });
        }, 16);
    }
    onRender() {
        const { id, title, message, cancelTitle, confirmTitle, destructive, disabled, dark, onCancel, onConfirm } = this.viewModel;
        const c = themeColors(dark);
        const entered = this.state.entered;
        __v("view", { position: "absolute", left: 0, top: 0, right: 0, bottom: 0, zIndex: 10, justifyContent: "center", alignItems: "center", padding: 20 }, () => {
            __v("view", { position: "absolute", left: 0, top: 0, right: 0, bottom: 0, backgroundColor: c.overlay, opacity: entered ? 1 : 0, onTap: disabled ? undefined : onCancel, accessibilityNavigation: "ignored" });
            __v(GlassPanel, { variant: "dialog", dark: Boolean(dark), accessibilityId: id, accessibilityLabel: title, width: "100%", maxWidth: 300, padding: 14, borderRadius: radii.alert, backgroundColor: Device.isAndroid() ? c.alert : undefined, borderWidth: 0.5, borderColor: c.border, gap: 12, opacity: entered ? 1 : 0, scaleX: entered ? 1 : 0.94, scaleY: entered ? 1 : 0.94, boxShadow: elevation.dialog }, () => {
                __v("view", { padding: 8, gap: 6 }, () => {
                    __v("label", { value: title, color: c.ink, font: type.section, textAlign: "center", accessibilityCategory: "header", numberOfLines: 0 });
                    __v("label", { accessibilityId: `${id}-message`, value: message, color: c.muted, font: type.body, textAlign: "center", numberOfLines: 0 });
                });
                __v("view", { flexDirection: "row", gap: 8 }, () => {
                    __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                        __v(Button, { id: `${id}-cancel`, title: cancelTitle, variant: "quiet", disabled: disabled, dark: dark, onPress: onCancel });
                    });
                    __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                        __v(Button, { id: `${id}-confirm`, title: confirmTitle, variant: destructive ? 'danger' : 'primary', disabled: disabled, dark: dark, onPress: onConfirm });
                    });
                });
            });
        });
    }
}
