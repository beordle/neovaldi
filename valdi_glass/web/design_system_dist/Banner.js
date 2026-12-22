import { __v, StatefulComponent } from '../valdi_core_shim.mjs';
import { Icon } from './Icon.js';
import { triggerHaptic } from './haptics.js';
import { radii, themeColors, type } from './tokens.js';

/** Cross-platform inline status banner — 100% token-driven via themeColors().banners. */
export class Banner extends StatefulComponent {
    state = { pressing: null };
    onRender() {
        const { id, tone = 'info', title, message, actionTitle, dark, onAction, onDismiss } = this.viewModel;
        const c = themeColors(dark);
        const style = (c.banners && c.banners[tone]) || c.banners.info;
        __v("view", { accessibilityId: id, paddingLeft: 14, paddingRight: 12, paddingTop: 12, paddingBottom: 12, borderRadius: radii.group, backgroundColor: style.bg, borderWidth: 0.75, borderColor: c.border, flexDirection: "row", alignItems: "center", gap: 10 }, () => {
            __v("view", { width: 26, height: 26, borderRadius: 13, backgroundColor: style.fg, justifyContent: "center", alignItems: "center", accessibilityNavigation: "ignored" }, () => {
                __v(Icon, { name: style.icon, size: 14, color: c.onAccent });
            });
            __v("view", { flexGrow: 1, flexShrink: 1, minWidth: 0, gap: 2 }, () => {
                __v("label", { value: title, font: type.button, color: c.ink, numberOfLines: 0 });
                message && __v("label", { value: message, font: type.detail, color: c.muted, numberOfLines: 0 });
            });
            actionTitle && onAction && __v("view", { class: "oc-pill-button", accessibilityId: id ? `${id}-action` : 'banner-action', accessibilityLabel: actionTitle, accessibilityCategory: "button", touchAreaExtension: 6, onTouchStart: () => this.setState({ pressing: 'action' }), onTouchEnd: () => this.setState({ pressing: null }), onTap: () => { triggerHaptic('light'); onAction(); }, opacity: this.state.pressing === 'action' ? 0.72 : 1, minHeight: 36, paddingLeft: 10, paddingRight: 10, borderRadius: radii.pill, backgroundColor: c.surfaceStrong, justifyContent: "center", alignItems: "center" }, () => {
                __v("label", { value: actionTitle, font: type.detail, color: style.fg });
            });
            onDismiss && __v("view", { accessibilityId: id ? `${id}-dismiss` : 'banner-dismiss', accessibilityLabel: "\u5173\u95ED\u63D0\u793A", accessibilityCategory: "button", touchAreaExtension: 8, onTouchStart: () => this.setState({ pressing: 'dismiss' }), onTouchEnd: () => this.setState({ pressing: null }), onTap: () => { triggerHaptic('light'); onDismiss(); }, opacity: this.state.pressing === 'dismiss' ? 0.6 : 1, width: 40, height: 40, justifyContent: "center", alignItems: "center" }, () => {
                __v(Icon, { name: "close", size: 14, color: c.muted });
            });
        });
    }
}
