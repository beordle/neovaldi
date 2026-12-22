import { __v } from '../valdi_core_shim.mjs';
import { Component, StatefulComponent } from '../valdi_core_shim.mjs';
import { Icon } from './Icon.js';
import { triggerHaptic } from './haptics.js';
import { radii, themeColors, type } from './tokens.js';
export class SettingsGroup extends Component {
    onRender() {
        const c = themeColors(this.viewModel.dark);
        __v("view", { gap: 7 }, () => {
            __v("label", { value: this.viewModel.title, color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
            __v("view", { borderRadius: radii.group, squircleN: c.squircleN, backgroundColor: c.surface, borderWidth: c.borderWidth, borderColor: c.border, slowClipping: true }, () => {
                __v("slot", {});
            });
        });
    }
}
export class SettingsRow extends StatefulComponent {
    state = { pressing: false };
    onRender() {
        const { id, title, subtitle, detail, icon, showChevron = true, destructive, selected, disabled, divider, dark, onSelect } = this.viewModel;
        const c = themeColors(dark);
        const pressing = this.state.pressing && !disabled;
        const trailingIcon = selected ? 'check' : (icon ?? (showChevron && !disabled ? 'chevronRight' : undefined));
        const titleColor = disabled ? c.disabled : destructive ? c.danger : c.ink;
        __v("view", {}, () => {
            divider && __v("view", { height: 0.5, marginLeft: 16, backgroundColor: c.divider || c.border });
            __v("view", { minHeight: 52, paddingLeft: 16, paddingRight: 16, paddingTop: 10, paddingBottom: 10, gap: 8, flexDirection: "row", alignItems: "center", backgroundColor: pressing ? c.trackSubtle : undefined, opacity: disabled && !showChevron ? 0.45 : 1, accessibilityId: id, accessibilityLabel: detail ? `${title}，${detail}` : subtitle ? `${title}，${subtitle}` : title, accessibilityCategory: "button", accessibilityStateSelected: selected, accessibilityStateDisabled: disabled, touchAreaExtension: 2, onTouchStart: disabled ? undefined : () => this.setState({ pressing: true }), onTouchEnd: disabled ? undefined : () => this.setState({ pressing: false }), onTap: disabled ? undefined : () => { triggerHaptic('light'); onSelect(); } }, () => {
                subtitle ? __v("view", { flexGrow: 1, flexShrink: 1, minWidth: 0, gap: 3 }, () => {
                    __v("label", { value: title, font: type.body, color: titleColor, numberOfLines: 0 });
                    __v("label", { value: subtitle, font: type.detail, color: c.muted, numberOfLines: 0 });
                }) : __v("label", { value: title, font: type.body, color: titleColor, flexGrow: 1, flexShrink: 1, minWidth: 0, numberOfLines: 0 });
                detail && __v("label", { value: detail, font: type.body, color: disabled ? c.disabled : c.muted, maxWidth: "58%", flexShrink: 1, textAlign: "right", numberOfLines: 1 });
                trailingIcon && __v("view", { width: 18, alignItems: "flex-end", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
                    __v(Icon, { name: trailingIcon, size: 15, color: selected ? c.accent : destructive ? c.danger : c.disabled });
                });
            });
        });
    }
}
