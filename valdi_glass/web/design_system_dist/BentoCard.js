import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { Component, StatefulComponent } from '../valdi_core_shim.mjs';
import { systemFont, systemSemiboldFont } from '../valdi_core_shim.mjs';
import { Icon } from './Icon.js';
import { triggerHaptic } from './haptics.js';
import { themeColors } from './tokens.js';
/**
 * Multi-tone layered geometric Codex badge rendered purely with native Valdi views
 * for crisp Retina display across iOS UIKit, Android ValdiRootView, and Web.
 */
export class BentoGlyph extends Component {
    onRender() {
        const { name, muted } = this.viewModel;
        __v("view", { width: 30, height: 30, justifyContent: "center", alignItems: "center", opacity: muted ? 0.46 : 1, accessibilityNavigation: "ignored" }, () => {
            this.renderShape(name);
        });
    }
    renderShape(name) {
        if (name === 'channel') {
            __v("view", { width: 28, height: 24, borderRadius: 8, backgroundColor: "rgba(56, 189, 248, 0.18)", justifyContent: "center", alignItems: "center" }, () => {
                __v("view", { width: 20, height: 16, borderRadius: 8, borderWidth: 1.8, borderColor: "#38BDF8", justifyContent: "center", alignItems: "center" }, () => {
                    __v("view", { width: 12, height: 10, borderRadius: 5, borderWidth: 1.8, borderColor: "#0284C7", justifyContent: "center", alignItems: "center" }, () => {
                        __v("view", { width: 5, height: 5, borderRadius: 3, backgroundColor: "#0284C7" });
                    });
                });
            });
            return;
        }
        if (name === 'skill') {
            __v("view", { width: 26, height: 26, borderRadius: 9, backgroundColor: "#2563EB", justifyContent: "center", alignItems: "center" }, () => {
                __v("view", { flexDirection: "row", alignItems: "flex-end", gap: 2 }, () => {
                    __v("label", { value: "\u203A", font: systemSemiboldFont(15), color: "#FFFFFF" });
                    __v("view", { width: 6, height: 2.2, borderRadius: 1, backgroundColor: "#93C5FD", marginBottom: 3 });
                });
            });
            return;
        }
        if (name === 'memory') {
            __v("view", { width: 26, height: 24, justifyContent: "center", alignItems: "center" }, () => {
                __v("view", { position: "absolute", bottom: 1, width: 22, height: 9, borderRadius: 5, backgroundColor: "#C4B5FD" });
                __v("view", { position: "absolute", top: 7, width: 22, height: 9, borderRadius: 5, backgroundColor: "#8B5CF6" });
                __v("view", { position: "absolute", top: 2, width: 22, height: 9, borderRadius: 5, backgroundColor: "#6D28D9", justifyContent: "center", paddingLeft: 4 }, () => {
                    __v("view", { width: 6, height: 2, borderRadius: 1, backgroundColor: "rgba(255, 255, 255, 0.65)" });
                });
            });
            return;
        }
        if (name === 'connectors') {
            __v("view", { width: 26, height: 26, borderRadius: 13, borderWidth: 2.4, borderColor: "#2DD4BF", justifyContent: "center", alignItems: "center" }, () => {
                __v("view", { width: 11, height: 11, borderRadius: 4, backgroundColor: "#0D9488", justifyContent: "center", alignItems: "center" }, () => {
                    __v("view", { width: 4, height: 4, borderRadius: 2, backgroundColor: "#CCFBF1" });
                });
            });
            return;
        }
        if (name === 'files') {
            __v("view", { width: 28, height: 26 }, () => {
                __v("view", { position: "absolute", right: 2, top: 2, width: 17, height: 20, borderRadius: 4.5, backgroundColor: "#F59E0B" });
                __v("view", { position: "absolute", left: 3, bottom: 1, width: 18, height: 20, borderRadius: 4.5, backgroundColor: "#FDE047", paddingTop: 5, paddingLeft: 4 }, () => {
                    __v("view", { width: 9, height: 2, borderRadius: 1, backgroundColor: "rgba(180, 83, 9, 0.38)" });
                });
            });
            return;
        }
        if (name === 'website') {
            __v("view", { width: 26, height: 24, gap: 3 }, () => {
                __v("view", { flexDirection: "row", gap: 3, flexGrow: 1 }, () => {
                    __v("view", { flexGrow: 1, borderRadius: 3.5, backgroundColor: "#38BDF8" });
                    __v("view", { width: 9, borderRadius: 3, backgroundColor: "#BAE6FD" });
                });
                __v("view", { flexDirection: "row", gap: 3, flexGrow: 1 }, () => {
                    __v("view", { width: 9, borderRadius: 3, backgroundColor: "#7DD3FC" });
                    __v("view", { flexGrow: 1, borderRadius: 3.5, backgroundColor: "#0EA5E9" });
                });
            });
            return;
        }
        if (name === 'model') {
            __v("view", { width: 26, height: 22, justifyContent: "space-between", paddingTop: 3, paddingBottom: 3 }, () => {
                __v("view", { width: "100%", height: 7, justifyContent: "center" }, () => {
                    __v("view", { width: "100%", height: 2.4, borderRadius: 1.2, backgroundColor: "#A855F7" });
                    __v("view", { position: "absolute", left: 5, width: 8, height: 8, borderRadius: 4, backgroundColor: "#FFFFFF", borderWidth: 2.4, borderColor: "#9333EA" });
                });
                __v("view", { width: "100%", height: 7, justifyContent: "center" }, () => {
                    __v("view", { width: "100%", height: 2.4, borderRadius: 1.2, backgroundColor: "#A855F7" });
                    __v("view", { position: "absolute", right: 5, width: 8, height: 8, borderRadius: 4, backgroundColor: "#FFFFFF", borderWidth: 2.4, borderColor: "#9333EA" });
                });
            });
            return;
        }
        if (name === 'diagnostics') {
            __v("view", { width: 26, height: 26, borderRadius: 13, backgroundColor: "#FFE4E6", flexDirection: "row", alignItems: "center", justifyContent: "center", gap: 2 }, () => {
                __v("view", { width: 2.5, height: 7, borderRadius: 1.5, backgroundColor: "#FB7185" });
                __v("view", { width: 2.5, height: 14, borderRadius: 1.5, backgroundColor: "#E11D48" });
                __v("view", { width: 2.5, height: 10, borderRadius: 1.5, backgroundColor: "#F43F5E" });
                __v("view", { width: 2.5, height: 5, borderRadius: 1.5, backgroundColor: "#FB7185" });
            });
            return;
        }
        if (name === 'settings') {
            __v("view", { width: 26, height: 26, borderRadius: 13, backgroundColor: "#EEF2FF", justifyContent: "center", alignItems: "center" }, () => {
                __v("view", { width: 11, height: 11, borderRadius: 6, borderWidth: 2.4, borderColor: "#4F46E5" });
            });
            return;
        }
        if (name === 'botProfile') {
            __v("view", { width: 26, height: 26, borderRadius: 13, backgroundColor: "#F3E8FF", justifyContent: "center", alignItems: "center", gap: 2 }, () => {
                __v("view", { width: 7, height: 7, borderRadius: 4, backgroundColor: "#7E22CE" });
                __v("view", { width: 13, height: 5, borderRadius: 3, backgroundColor: "#A855F7" });
            });
            return;
        }
        // 'manage'
        __v("view", { width: 26, height: 24, borderRadius: 7, backgroundColor: "#F2F2F7", justifyContent: "center", paddingLeft: 6, paddingRight: 6, gap: 3.2 }, () => {
            __v("view", { width: 13, height: 2, borderRadius: 1, backgroundColor: "#6E6E77" });
            __v("view", { flexDirection: "row", alignItems: "center", justifyContent: "space-between" }, () => {
                __v("view", { width: 8, height: 2, borderRadius: 1, backgroundColor: "#6E6E77" });
                __v("view", { width: 4, height: 4, borderRadius: 2, backgroundColor: "#7063FE" });
            });
            __v("view", { width: 11, height: 2, borderRadius: 1, backgroundColor: "#6E6E77" });
        });
    }
}
/**
 * Codex-inspired 2-column Bento capability card:
 * top-left crisp title, top-right status/chevron, bottom-left colorful layered glyph,
 * and responsive spring press feedback.
 */
export class BentoCard extends StatefulComponent {
    state = { pressing: false };
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    onRender() {
        const { id, title, status, statusTone = 'default', glyph, compact, mutedTitle, expandable, expanded, locked, disabled, dark, onPress, } = this.viewModel;
        const c = themeColors(dark);
        const pressing = this.state.pressing && !disabled;
        const titleColor = locked || disabled ? c.disabled : mutedTitle ? c.muted : c.ink;
        const statusColor = statusTone === 'warning' ? '#D97706' : c.muted;
        __v("view", { accessibilityId: id, accessibilityLabel: status ? `${title}，${status}` : title, accessibilityCategory: "button", accessibilityStateDisabled: disabled, accessibilityStateSelected: expandable ? Boolean(expanded) : undefined, touchAreaExtension: 3, onTouchStart: disabled ? undefined : () => this.setPressing(true), onTouchEnd: disabled ? undefined : () => this.setPressing(false), onTap: disabled ? undefined : () => {
                triggerHaptic(expandable ? 'selection' : 'light');
                onPress();
            }, width: "100%", height: compact ? 92 : 102, padding: 15, borderRadius: 22, backgroundColor: locked
                ? (dark ? 'rgba(28, 28, 30, 0.62)' : 'rgba(255, 255, 255, 0.68)')
                : c.surface, borderWidth: 0.5, borderColor: dark ? c.border : 'rgba(17, 17, 24, 0.05)', boxShadow: locked ? undefined : 'complex 0 2 10 rgba(17, 17, 24, 0.025)', justifyContent: "space-between", scaleX: pressing ? 0.975 : 1, scaleY: pressing ? 0.975 : 1, opacity: disabled ? 0.48 : pressing ? 0.65 : 1 }, () => {
            __v("view", { width: "100%", flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 6 }, () => {
                __v("label", { value: title, font: systemSemiboldFont(compact ? 14.5 : 15.5), color: titleColor, flexShrink: 1, minWidth: 0, numberOfLines: 1 });
                expandable ? (__v("view", { width: 18, height: 18, alignItems: "flex-end", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
                    __v(Icon, { name: expanded ? 'chevronUp' : 'chevronRight', size: 14, color: c.muted });
                })) : status ? (__v("label", { value: status, font: statusTone === 'warning' ? systemSemiboldFont(11.5) : systemFont(11.5), color: statusColor, maxWidth: "54%", numberOfLines: 1, textAlign: "right" })) : null;
            });
            __v("view", { width: "100%", flexDirection: "row", alignItems: "flex-end", justifyContent: "space-between", gap: 6 }, () => {
                __v(BentoGlyph, { name: glyph, muted: locked || disabled });
                compact && status ? (__v("label", { value: status, font: systemFont(11), color: c.muted, flexShrink: 1, numberOfLines: 1, textAlign: "right" })) : null;
            });
        });
    }
}
