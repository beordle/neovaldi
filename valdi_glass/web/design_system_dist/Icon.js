import { __v } from '../valdi_core_shim.mjs';
import { Component } from '../valdi_core_shim.mjs';
import { systemSemiboldFont } from '../valdi_core_shim.mjs';
const paths = {
    home: '<path d="M3.5 10.5L12 3.5L20.5 10.5V19.5C20.5 20.3 19.8 21 19 21H14.5V14.5H9.5V21H5C4.2 21 3.5 20.3 3.5 19.5V10.5Z" stroke="black" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
    inbox: '<rect x="3" y="5" width="18" height="14" rx="3" stroke="black" stroke-width="1.9"/><path d="M4.5 7L12 13L19.5 7" stroke="black" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
    gear: '<circle cx="12" cy="12" r="3.2" stroke="black" stroke-width="1.9"/><path d="M12 2.8V5.2M12 18.8V21.2M4.9 4.9L6.6 6.6M17.4 17.4L19.1 19.1M2.8 12H5.2M18.8 12H21.2M4.9 19.1L6.6 17.4M17.4 6.6L19.1 4.9" stroke="black" stroke-width="1.9" stroke-linecap="round"/>',
    chat: '<path d="M12 20.25c4.97 0 9-3.694 9-8.25s-4.03-8.25-9-8.25S3 7.444 3 12c0 2.104.859 4.023 2.273 5.48.432.447.74 1.04.586 1.641a4.5 4.5 0 0 1-.923 1.785A6 6 0 0 0 6 21c1.282 0 2.47-.402 3.445-1.087.81.22 1.668.337 2.555.337Z" stroke="black" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
    clock: '<circle cx="12" cy="12" r="9" stroke="black" stroke-width="1.9"/><path d="M12 6.5V12H16.2" stroke="black" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
    sliders: '<path d="M10.5 6H20.25M3.75 6H7.5M10.5 18H20.25M3.75 18H7.5M16.5 12H20.25M3.75 12H13.5" stroke="black" stroke-width="1.9" stroke-linecap="round"/><circle cx="9" cy="6" r="1.7" stroke="black" stroke-width="1.8"/><circle cx="15" cy="12" r="1.7" stroke="black" stroke-width="1.8"/><circle cx="9" cy="18" r="1.7" stroke="black" stroke-width="1.8"/>',
    chevronLeft: '<path d="M15 5L8 12L15 19" stroke="black" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
    chevronRight: '<path d="M9 5L16 12L9 19" stroke="black" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>',
    chevronUp: '<path d="M5 15L12 8L19 15" stroke="black" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>',
    check: '<path d="M5 12.5L10 17.5L19 7" stroke="black" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
    info: '<path d="M12 10.5V17" stroke="black" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="7" r="1.2" fill="black"/>',
    warning: '<path d="M12 6.5V13" stroke="black" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="17" r="1.2" fill="black"/>',
    close: '<path d="M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5" stroke="black" stroke-width="2.1" stroke-linecap="round"/>',
    sparkle: '<path d="M12 3L14.2 9.8L21 12L14.2 14.2L12 21L9.8 14.2L3 12L9.8 9.8L12 3Z" stroke="black" stroke-width="1.8" stroke-linejoin="round"/>',
    plus: '<path d="M12 5V19M5 12H19" stroke="black" stroke-width="2.1" stroke-linecap="round"/>',
    external: '<path d="M7 17L17 7M9 7H17V15" stroke="black" stroke-width="2.0" stroke-linecap="round" stroke-linejoin="round"/>',
    sunDim: '<circle cx="12" cy="12" r="3.6" stroke="black" stroke-width="1.9"/><path d="M12 4.5V5.5M12 18.5V19.5M4.5 12H5.5M18.5 12H19.5M6.7 6.7L7.4 7.4M16.6 16.6L17.3 17.3M6.7 17.3L7.4 16.6M16.6 7.4L17.3 6.7" stroke="black" stroke-width="1.8" stroke-linecap="round"/>',
    sunMax: '<circle cx="12" cy="12" r="4" stroke="black" stroke-width="1.9"/><path d="M12 2.5V5M12 19V21.5M2.5 12H5M19 12H21.5M5.3 5.3L7.1 7.1M16.9 16.9L18.7 18.7M5.3 18.7L7.1 16.9M16.9 7.1L18.7 5.3" stroke="black" stroke-width="1.9" stroke-linecap="round"/>',
    toggle: '<rect x="3" y="7" width="18" height="10" rx="5" stroke="black" stroke-width="1.9"/><circle cx="16" cy="12" r="3" fill="black"/>',
    slider: '<path d="M4 12H20" stroke="black" stroke-width="2" stroke-linecap="round"/><circle cx="14" cy="12" r="3.5" fill="black"/>',
    segmented: '<rect x="3" y="7" width="18" height="10" rx="5" stroke="black" stroke-width="1.8"/><rect x="4.8" y="8.8" width="8.5" height="6.4" rx="3.2" fill="black"/>',
    textfield: '<rect x="3" y="6" width="18" height="12" rx="3.5" stroke="black" stroke-width="1.8"/><path d="M7.5 9.5V14.5" stroke="black" stroke-width="1.8" stroke-linecap="round"/>',
    tabbar: '<rect x="3" y="12.5" width="18" height="6.5" rx="3.25" stroke="black" stroke-width="1.8"/><circle cx="8" cy="15.75" r="1.2" fill="black"/><circle cx="12" cy="15.75" r="1.2" fill="black"/><circle cx="16" cy="15.75" r="1.2" fill="black"/>',
    pagecontrol: '<circle cx="6.5" cy="12" r="1.8" fill="black"/><circle cx="12" cy="12" r="1.8" fill="black" opacity="0.45"/><circle cx="17.5" cy="12" r="1.8" fill="black" opacity="0.45"/>',
    list: '<path d="M4 7H20M4 12H20M4 17H15" stroke="black" stroke-width="2" stroke-linecap="round"/>',
    sheet: '<rect x="4" y="4.5" width="16" height="15" rx="3.5" stroke="black" stroke-width="1.8"/><path d="M4 13.5H20" stroke="black" stroke-width="1.7"/>',
};
function svgUri(name) {
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">${paths[name]}</svg>`;
    return `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`;
}
const nativeGlyphs = {
    home: '⌂',
    inbox: '✉\uFE0E',
    gear: '⚙\uFE0E',
    chevronLeft: '‹',
    chevronRight: '›',
    chevronUp: '⌃',
    check: '✓',
    info: 'ⓘ',
    warning: '!',
    close: '✕',
    sparkle: '✦',
    plus: '+',
    external: '↗',
    sunDim: '◐',
    sunMax: '☀\uFE0E',
};
const isWeb = typeof globalThis.document !== 'undefined';
function renderNativeVector(name, size, color) {
    if (name === 'chat') {
        const bubbleW = Math.round(size * 0.84);
        const bubbleH = Math.round(size * 0.72);
        __v("view", { width: size, height: size, alignItems: "center", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: bubbleW, height: bubbleH, borderRadius: Math.round(bubbleH * 0.48), borderWidth: 1.8, borderColor: color });
            __v("view", { position: "absolute", left: Math.round(size * 0.16), bottom: Math.round(size * 0.12), width: Math.max(4, Math.round(size * 0.22)), height: Math.max(4, Math.round(size * 0.22)), borderRadius: 2, borderWidth: 1.8, borderColor: color, backgroundColor: "transparent" });
        });
        return true;
    }
    if (name === 'clock') {
        const circle = Math.round(size * 0.84);
        __v("view", { width: size, height: size, alignItems: "center", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: circle, height: circle, borderRadius: 99, borderWidth: 1.8, borderColor: color, alignItems: "center", justifyContent: "center" }, () => {
                __v("view", { position: "absolute", top: Math.round(circle * 0.22), width: 1.8, height: Math.round(circle * 0.3), borderRadius: 1, backgroundColor: color });
                __v("view", { position: "absolute", left: Math.round(circle * 0.48), width: Math.round(circle * 0.26), height: 1.8, borderRadius: 1, backgroundColor: color });
            });
        });
        return true;
    }
    if (name === 'sliders') {
        const knob = Math.max(4, Math.round(size * 0.22));
        __v("view", { width: size, height: size, justifyContent: "center", gap: Math.max(3, Math.round(size * 0.18)), paddingLeft: 2, paddingRight: 2, accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: "100%", height: knob, justifyContent: "center" }, () => {
                __v("view", { width: "100%", height: 1.7, borderRadius: 1, backgroundColor: color });
                __v("view", { position: "absolute", left: "24%", width: knob, height: knob, borderRadius: 99, backgroundColor: color });
            });
            __v("view", { width: "100%", height: knob, justifyContent: "center" }, () => {
                __v("view", { width: "100%", height: 1.7, borderRadius: 1, backgroundColor: color });
                __v("view", { position: "absolute", left: "58%", width: knob, height: knob, borderRadius: 99, backgroundColor: color });
            });
            __v("view", { width: "100%", height: knob, justifyContent: "center" }, () => {
                __v("view", { width: "100%", height: 1.7, borderRadius: 1, backgroundColor: color });
                __v("view", { position: "absolute", left: "28%", width: knob, height: knob, borderRadius: 99, backgroundColor: color });
            });
        });
        return true;
    }
    if (name === 'toggle') {
        __v("view", { width: size, height: Math.round(size * 0.6), borderRadius: 99, borderWidth: 1.6, borderColor: color, paddingLeft: 2, paddingRight: 2, justifyContent: "center", alignItems: "flex-end", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: Math.max(5, Math.round(size * 0.34)), height: Math.max(5, Math.round(size * 0.34)), borderRadius: 99, backgroundColor: color });
        });
        return true;
    }
    if (name === 'slider') {
        __v("view", { width: size, height: size, justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: "100%", height: 2, borderRadius: 1, backgroundColor: color, opacity: 0.45 });
            __v("view", { position: "absolute", left: Math.round(size * 0.48), width: Math.max(6, Math.round(size * 0.36)), height: Math.max(6, Math.round(size * 0.36)), borderRadius: 99, backgroundColor: color });
        });
        return true;
    }
    if (name === 'segmented') {
        __v("view", { width: size, height: Math.round(size * 0.62), borderRadius: 5, borderWidth: 1.5, borderColor: color, padding: 2, flexDirection: "row", alignItems: "center", gap: 2, accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: "46%", height: "100%", borderRadius: 3, backgroundColor: color });
            __v("view", { width: 1, height: "65%", backgroundColor: color, opacity: 0.45 });
        });
        return true;
    }
    if (name === 'textfield') {
        __v("view", { width: size, height: Math.round(size * 0.7), borderRadius: 4, borderWidth: 1.5, borderColor: color, paddingLeft: 4, justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: 1.6, height: Math.max(6, Math.round(size * 0.34)), backgroundColor: color });
        });
        return true;
    }
    if (name === 'tabbar') {
        __v("view", { width: size, height: Math.round(size * 0.48), borderRadius: 99, borderWidth: 1.5, borderColor: color, flexDirection: "row", alignItems: "center", justifyContent: "space-around", paddingLeft: 2, paddingRight: 2, accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: 3, height: 3, borderRadius: 2, backgroundColor: color });
            __v("view", { width: 3, height: 3, borderRadius: 2, backgroundColor: color, opacity: 0.55 });
            __v("view", { width: 3, height: 3, borderRadius: 2, backgroundColor: color, opacity: 0.55 });
        });
        return true;
    }
    if (name === 'pagecontrol') {
        __v("view", { width: size, height: size, flexDirection: "row", alignItems: "center", justifyContent: "center", gap: 3, accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: 4, height: 4, borderRadius: 2, backgroundColor: color });
            __v("view", { width: 4, height: 4, borderRadius: 2, backgroundColor: color, opacity: 0.4 });
            __v("view", { width: 4, height: 4, borderRadius: 2, backgroundColor: color, opacity: 0.4 });
        });
        return true;
    }
    if (name === 'list') {
        __v("view", { width: size, height: size, justifyContent: "center", gap: 3, accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: "100%", height: 1.8, borderRadius: 1, backgroundColor: color });
            __v("view", { width: "100%", height: 1.8, borderRadius: 1, backgroundColor: color });
            __v("view", { width: "70%", height: 1.8, borderRadius: 1, backgroundColor: color });
        });
        return true;
    }
    if (name === 'sheet') {
        __v("view", { width: Math.round(size * 0.84), height: Math.round(size * 0.84), borderRadius: 4, borderWidth: 1.5, borderColor: color, justifyContent: "flex-end", accessibilityNavigation: "ignored" }, () => {
            __v("view", { width: "100%", height: 1.4, backgroundColor: color, marginBottom: 4 });
        });
        return true;
    }
    return false;
}
/** Cross-platform SF-Symbol-proportioned vector icon rendered via tinted SVG ImageView on Web and geometric/glyph fallback on native. */
export class Icon extends Component {
    onRender() {
        const { name, size = 22, color } = this.viewModel;
        if (isWeb) {
            __v("image", { src: svgUri(name), width: size, height: size, objectFit: "contain", tint: color, accessibilityNavigation: "ignored" });
            return;
        }
        if (renderNativeVector(name, size, color))
            return;
        __v("view", { width: size, height: size, alignItems: "center", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
            __v("label", { value: nativeGlyphs[name] ?? '•', font: systemSemiboldFont(Math.max(12, Math.round(size * 0.85))), color: color, textAlign: "center" });
        });
    }
}
