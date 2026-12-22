import { __v } from '../valdi_core_shim.mjs';
import { Component } from '../valdi_core_shim.mjs';
import { Button } from './Button.js';
import { Icon } from './Icon.js';
import { radii, themeColors, type } from './tokens.js';
/** Cross-platform centered empty state container with optional primary action. */
export class EmptyState extends Component {
    onRender() {
        const { id, icon = 'sparkle', title, description, actionTitle, dark, onAction } = this.viewModel;
        const c = themeColors(dark);
        __v("view", { accessibilityId: id, padding: 24, borderRadius: radii.group, squircleN: c.squircleN, borderWidth: c.borderWidth, borderColor: c.border, backgroundColor: c.surface, alignItems: "center", gap: 10 }, () => {
            __v("view", { width: 48, height: 48, borderRadius: 24, backgroundColor: c.trackSoft, alignItems: "center", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
                __v(Icon, { name: icon, size: 24, color: c.accent });
            });
            __v("label", { value: title, font: type.section, color: c.ink, textAlign: "center" });
            __v("label", { value: description, font: type.detail, color: c.muted, textAlign: "center", numberOfLines: 0 });
            actionTitle && onAction && __v("view", { paddingTop: 4 }, () => {
                __v(Button, { id: id ? `${id}-action` : 'empty-state-action', title: actionTitle, dark: dark, onPress: onAction });
            });
        });
    }
}
