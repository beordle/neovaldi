import { systemFont, systemSemiboldFont } from '../valdi_core_shim.mjs';

// =============================================================================
// 1. Semantic Theme Color Tokens (100% SSOT across Aurora / Mist / Midnight)
// =============================================================================
export const lightColors = {
    canvas: 'rgba(242, 245, 255, 0.0)',
    surface: 'rgba(255, 255, 255, 0.68)',
    surfaceStrong: 'rgba(255, 255, 255, 0.86)',
    recessed: 'rgba(226, 232, 246, 0.72)',
    border: 'rgba(255, 255, 255, 0.80)',
    divider: 'rgba(40, 48, 72, 0.11)',
    ink: '#141622',
    onAccent: '#FFFFFF',
    knob: '#FFFFFF',
    muted: 'rgba(30, 36, 56, 0.66)',
    disabled: 'rgba(30, 36, 56, 0.36)',
    accent: '#0A84FF',
    success: '#28CD41',
    warning: '#FF9F0A',
    danger: '#FF3B30',
    dangerSurface: 'rgba(255, 59, 48, 0.14)',
    trackOff: 'rgba(60, 66, 86, 0.24)',
    trackSoft: 'rgba(10, 132, 255, 0.14)',
    trackSubtle: 'rgba(255, 255, 255, 0.42)',
    tabIndicator: 'rgba(120, 120, 128, 0.16)',
    overlay: 'rgba(18, 22, 34, 0.36)',
    alert: 'rgba(250, 252, 255, 0.88)',
    insetCard: 'rgba(255, 255, 255, 0.44)',
    insetBorder: 'rgba(255, 255, 255, 0.74)',
    sliderWell: 'rgba(20, 24, 40, 0.10)',
    sliderWellBorder: 'rgba(255, 255, 255, 0.68)',
    sliderFill: 'rgba(255, 255, 255, 0.94)',
    sliderFillInk: '#171923',
    badgeRim: 'rgba(255, 255, 255, 0.36)',
    calcFnBg: 'rgba(20, 24, 40, 0.14)',
    calcNumBg: 'rgba(255, 255, 255, 0.68)',
    calcOpBg: '#FF9F0A',
    calcKeyBorder: 'rgba(255, 255, 255, 0.82)',
    calcOpBorder: 'rgba(255, 255, 255, 0.32)',
    tileWifiOn: 'rgba(10, 132, 255, 0.24)',
    tileAirDropOn: 'rgba(48, 209, 88, 0.20)',
    tileOff: 'rgba(255, 255, 255, 0.26)',
    banners: {
        info:    { bg: 'rgba(235, 242, 255, 0.88)', fg: '#0A84FF', icon: 'info' },
        success: { bg: 'rgba(232, 248, 238, 0.88)', fg: '#1D7A39', icon: 'check' },
        warning: { bg: 'rgba(254, 244, 228, 0.88)', fg: '#9C5B00', icon: 'warning' },
        danger:  { bg: 'rgba(251, 231, 233, 0.88)', fg: '#AD2134', icon: 'warning' },
    },
};

export const auroraColors = {
    canvas: 'rgba(14, 16, 30, 0.0)',
    surface: 'rgba(18, 22, 40, 0.44)',
    surfaceStrong: 'rgba(22, 26, 48, 0.68)',
    recessed: 'rgba(12, 16, 32, 0.50)',
    border: 'rgba(255, 255, 255, 0.22)',
    divider: 'rgba(255, 255, 255, 0.12)',
    ink: '#FFFFFF',
    onAccent: '#FFFFFF',
    knob: '#FFFFFF',
    muted: 'rgba(235, 242, 255, 0.78)',
    disabled: 'rgba(235, 242, 255, 0.38)',
    accent: '#38BDF8',
    success: '#30D158',
    warning: '#FF9F0A',
    danger: '#FF5E62',
    dangerSurface: 'rgba(255, 69, 58, 0.22)',
    trackOff: 'rgba(255, 255, 255, 0.22)',
    trackSoft: 'rgba(255, 255, 255, 0.18)',
    trackSubtle: 'rgba(255, 255, 255, 0.10)',
    tabIndicator: 'rgba(255, 255, 255, 0.22)',
    overlay: 'rgba(6, 8, 18, 0.56)',
    alert: 'rgba(24, 28, 48, 0.86)',
    insetCard: 'rgba(10, 14, 26, 0.38)',
    insetBorder: 'rgba(255, 255, 255, 0.18)',
    sliderWell: 'rgba(0, 0, 0, 0.28)',
    sliderWellBorder: 'rgba(255, 255, 255, 0.20)',
    sliderFill: 'rgba(255, 255, 255, 0.92)',
    sliderFillInk: '#171923',
    badgeRim: 'rgba(255, 255, 255, 0.28)',
    calcFnBg: 'rgba(255, 255, 255, 0.22)',
    calcNumBg: 'rgba(24, 28, 44, 0.52)',
    calcOpBg: '#FF9F0A',
    calcKeyBorder: 'rgba(255, 255, 255, 0.14)',
    calcOpBorder: 'rgba(255, 255, 255, 0.30)',
    tileWifiOn: 'rgba(10, 132, 255, 0.30)',
    tileAirDropOn: 'rgba(48, 209, 88, 0.24)',
    tileOff: 'rgba(255, 255, 255, 0.08)',
    banners: {
        info:    { bg: 'rgba(56, 189, 248, 0.22)', fg: '#38BDF8', icon: 'info' },
        success: { bg: 'rgba(48, 209, 88, 0.22)',  fg: '#30D158', icon: 'check' },
        warning: { bg: 'rgba(255, 159, 10, 0.22)', fg: '#FF9F0A', icon: 'warning' },
        danger:  { bg: 'rgba(255, 69, 58, 0.24)',  fg: '#FF5E62', icon: 'warning' },
    },
};

export const darkColors = {
    canvas: 'rgba(10, 12, 20, 0.0)',
    surface: 'rgba(26, 28, 38, 0.68)',
    surfaceStrong: 'rgba(34, 36, 48, 0.84)',
    recessed: 'rgba(42, 44, 56, 0.72)',
    border: 'rgba(255, 255, 255, 0.15)',
    divider: 'rgba(255, 255, 255, 0.10)',
    ink: '#FFFFFF',
    onAccent: '#FFFFFF',
    knob: '#FFFFFF',
    muted: 'rgba(235, 235, 245, 0.64)',
    disabled: 'rgba(235, 235, 245, 0.32)',
    accent: '#4C7EFF',
    success: '#30D158',
    warning: '#FF9F0A',
    danger: '#FF453A',
    dangerSurface: 'rgba(255, 69, 58, 0.18)',
    trackOff: 'rgba(120, 120, 128, 0.36)',
    trackSoft: 'rgba(255, 255, 255, 0.14)',
    trackSubtle: 'rgba(255, 255, 255, 0.08)',
    tabIndicator: 'rgba(120, 120, 128, 0.28)',
    overlay: 'rgba(0, 0, 0, 0.56)',
    alert: 'rgba(36, 38, 48, 0.90)',
    insetCard: 'rgba(16, 18, 28, 0.54)',
    insetBorder: 'rgba(255, 255, 255, 0.14)',
    sliderWell: 'rgba(0, 0, 0, 0.34)',
    sliderWellBorder: 'rgba(255, 255, 255, 0.14)',
    sliderFill: 'rgba(255, 255, 255, 0.90)',
    sliderFillInk: '#171923',
    badgeRim: 'rgba(255, 255, 255, 0.24)',
    calcFnBg: 'rgba(255, 255, 255, 0.18)',
    calcNumBg: 'rgba(34, 36, 48, 0.72)',
    calcOpBg: '#FF9F0A',
    calcKeyBorder: 'rgba(255, 255, 255, 0.12)',
    calcOpBorder: 'rgba(255, 255, 255, 0.26)',
    tileWifiOn: 'rgba(10, 132, 255, 0.28)',
    tileAirDropOn: 'rgba(48, 209, 88, 0.22)',
    tileOff: 'rgba(255, 255, 255, 0.07)',
    banners: {
        info:    { bg: 'rgba(76, 126, 255, 0.20)', fg: '#4C7EFF', icon: 'info' },
        success: { bg: 'rgba(48, 209, 88, 0.20)',  fg: '#30D158', icon: 'check' },
        warning: { bg: 'rgba(255, 159, 10, 0.20)', fg: '#FF9F0A', icon: 'warning' },
        danger:  { bg: 'rgba(255, 69, 58, 0.20)',  fg: '#FF453A', icon: 'warning' },
    },
};

export const colors = lightColors;

export function themeTokens(theme = 'aurora') {
    const isLight = (theme === 'mist' || theme === false);
    const base = isLight ? lightColors : (theme === 'midnight' ? darkColors : auroraColors);
    const mat = getActiveMaterial();
    const ov = isLight ? mat.overrideLight : mat.overrideDark;
    return {
        ...base,
        ...(ov || {}),
        borderWidth: mat.borderWidth,
        squircleN: mat.squircleN,
    };
}

export function themeColors(dark = false) {
    if (typeof dark === 'string') return themeTokens(dark);
    return dark ? auroraColors : lightColors;
}

// =============================================================================
// 2. macOS Window Chrome & Semantic Badge Gradient Tokens
// =============================================================================
export const trafficLights = {
    close: '#FF5F56',
    minimize: '#FFBD2E',
    zoom: '#27C93F',
};

export const badgeGradients = {
    brand:   { c1: '#FF5E62', c2: '#7C3AED', glow: 'rgba(124, 58, 237, 0.45)' },
    coral:   { c1: '#FF5E62', c2: '#FF9966', glow: 'rgba(255, 94, 98, 0.50)' },
    sky:     { c1: '#38BDF8', c2: '#2563EB', glow: 'rgba(56, 189, 248, 0.50)' },
    blue:    { c1: '#60A5FA', c2: '#2563EB', glow: 'rgba(59, 130, 246, 0.48)' },
    emerald: { c1: '#34D399', c2: '#059669', glow: 'rgba(52, 211, 153, 0.50)' },
    amber:   { c1: '#FBBF24', c2: '#EA580C', glow: 'rgba(251, 191, 36, 0.48)' },
    violet:  { c1: '#A78BFA', c2: '#7C3AED', glow: 'rgba(167, 139, 250, 0.48)' },
    pink:    { c1: '#F472B6', c2: '#DB2777', glow: 'rgba(244, 114, 182, 0.48)' },
    teal:    { c1: '#2DD4BF', c2: '#0D9488', glow: 'rgba(45, 212, 191, 0.48)' },
    indigo:  { c1: '#818CF8', c2: '#4F46E5', glow: 'rgba(129, 140, 248, 0.48)' },
    rose:    { c1: '#FB7185', c2: '#E11D48', glow: 'rgba(251, 113, 133, 0.48)' },
    slate:   { c1: '#94A3B8', c2: '#475569', glow: 'rgba(148, 163, 184, 0.40)' },
    cyan:    { c1: '#38BDF8', c2: '#0284C7', glow: 'rgba(56, 189, 248, 0.48)' },
    purple:  { c1: '#C084FC', c2: '#9333EA', glow: 'rgba(192, 132, 252, 0.48)' },
    gold:    { c1: '#FACC15', c2: '#CA8A04', glow: 'rgba(250, 204, 21, 0.48)' },
    green:   { c1: '#4ADE80', c2: '#16A34A', glow: 'rgba(74, 222, 128, 0.48)' },
    royal:   { c1: '#6366F1', c2: '#4338CA', glow: 'rgba(99, 102, 241, 0.48)' },
    muted:   { c1: '#64748B', c2: '#475569', glow: 'rgba(100, 116, 139, 0.30)' },
};

// =============================================================================
// 3. OKLab 3x3 Fluid MeshGradient Backdrop Tokens
// =============================================================================
export const meshPresets = {
    aurora: {
        palette: [0xFF4D38, 0x00B4FF, 0x0A3DFF, 0xD92B7A, 0x1E1B5E, 0x7C3AED, 0x0D9488, 0x06B6D4, 0xEC4899],
        points: [[0.05, 0.05], [0.52, 0.08], [0.95, 0.06], [0.08, 0.48], [0.46, 0.52], [0.92, 0.46], [0.10, 0.94], [0.48, 0.90], [0.94, 0.95]],
        fallback: '#141736',
        ribbons: [
            { top: 118, left: 260, width: 580, height: 34, c1: 'rgba(253, 224, 71, 0.78)', c2: 'rgba(251, 146, 60, 0.78)' },
            { top: 310, left: 60,  width: 440, height: 26, c1: 'rgba(56, 189, 248, 0.74)', c2: 'rgba(129, 140, 248, 0.74)' },
            { top: 530, left: 190, width: 620, height: 28, c1: 'rgba(244, 114, 182, 0.74)', c2: 'rgba(251, 113, 133, 0.74)' },
        ],
    },
    mist: {
        palette: [0xFFD6CE, 0xCBE8FF, 0xD8D4FF, 0xFFE3EC, 0xF5F7FF, 0xE2DCFF, 0xC6F2E8, 0xCFEAFF, 0xFAD7EB],
        points: [[0.06, 0.06], [0.50, 0.10], [0.94, 0.06], [0.08, 0.50], [0.48, 0.48], [0.92, 0.48], [0.08, 0.94], [0.50, 0.92], [0.94, 0.94]],
        fallback: '#EEF2FA',
        ribbons: [
            { top: 130, left: 240, width: 520, height: 34, c1: 'rgba(96, 165, 250, 0.28)', c2: 'rgba(167, 139, 250, 0.28)' },
            { top: 360, left: 70,  width: 420, height: 28, c1: 'rgba(52, 211, 153, 0.24)', c2: 'rgba(56, 189, 248, 0.24)' },
            { top: 560, left: 220, width: 540, height: 28, c1: 'rgba(244, 114, 182, 0.24)', c2: 'rgba(251, 191, 36, 0.22)' },
        ],
    },
    midnight: {
        palette: [0x1C1438, 0x0C2244, 0x10183A, 0x241236, 0x0A0D18, 0x1B1440, 0x08262B, 0x0C1C36, 0x26102A],
        points: [[0.05, 0.05], [0.50, 0.08], [0.95, 0.05], [0.08, 0.48], [0.48, 0.52], [0.92, 0.48], [0.08, 0.95], [0.50, 0.90], [0.94, 0.95]],
        fallback: '#0B0D14',
        ribbons: [
            { top: 140, left: 250, width: 540, height: 30, c1: 'rgba(56, 189, 248, 0.22)', c2: 'rgba(129, 140, 248, 0.22)' },
            { top: 440, left: 100, width: 480, height: 26, c1: 'rgba(192, 132, 252, 0.18)', c2: 'rgba(244, 114, 182, 0.18)' },
        ],
    },
};

// =============================================================================
// 4. Liquid Glass Optical Material Tokens (QuartzCore Tahoe 26 Spec)
// =============================================================================
export const glassMaterials = {
    sidebar: {
        radius: 26, bevel: 24, innerBevel: 5.5, refract: 20, blurLod: 1.55,
        rim: 0.95, sat: 1.42, lift: 0.022, edr: 1.50, innerShadow: 0.22, outerStroke: 0.16,
        tintDark: 'rgba(18, 22, 38, 0.26)', tintLight: 'rgba(255, 255, 255, 0.34)',
    },
    card: {
        radius: 30, bevel: 26, innerBevel: 6.0, refract: 22, blurLod: 1.45,
        rim: 1.00, sat: 1.48, lift: 0.024, edr: 1.58, innerShadow: 0.24, outerStroke: 0.14,
        tintDark: 'rgba(245, 248, 255, 0.14)', tintLight: 'rgba(255, 255, 255, 0.36)',
    },
    cardDeep: {
        radius: 30, bevel: 26, innerBevel: 6.0, refract: 22, blurLod: 1.45,
        rim: 1.00, sat: 1.48, lift: 0.022, edr: 1.55, innerShadow: 0.24, outerStroke: 0.14,
        tintDark: 'rgba(12, 16, 30, 0.30)', tintLight: 'rgba(255, 255, 255, 0.40)',
    },
    tile: {
        radius: 22, bevel: 18, innerBevel: 4.5, refract: 16, blurLod: 1.15,
        rim: 0.92, sat: 1.45, lift: 0.022, edr: 1.52, innerShadow: 0.18, outerStroke: 0.12,
        tintDark: 'rgba(10, 132, 255, 0.24)', tintLight: 'rgba(255, 255, 255, 0.32)',
    },
    capsule: {
        radius: 28, bevel: 18, innerBevel: 4.5, refract: 24, blurLod: 1.05,
        rim: 1.15, sat: 1.55, lift: 0.028, edr: 1.68, innerShadow: 0.18, outerStroke: 0.16,
        tintDark: 'rgba(245, 248, 255, 0.16)', tintLight: 'rgba(255, 255, 255, 0.30)',
    },
    floating: {
        radius: 28, bevel: 20, innerBevel: 5.0, refract: 28, blurLod: 0.72,
        rim: 1.25, sat: 1.65, lift: 0.032, edr: 1.85, innerShadow: 0.20, outerStroke: 0.18,
        tintDark: 'rgba(248, 250, 255, 0.14)', tintLight: 'rgba(255, 255, 255, 0.22)',
    },
    dialog: {
        radius: 30, bevel: 24, innerBevel: 5.5, refract: 22, blurLod: 1.50,
        rim: 1.05, sat: 1.45, lift: 0.024, edr: 1.55, innerShadow: 0.20, outerStroke: 0.16,
        tintDark: 'rgba(24, 28, 44, 0.56)', tintLight: 'rgba(250, 252, 255, 0.66)',
    },
    tabbar: {
        radius: 31, bevel: 20, innerBevel: 4.5, refract: 22, blurLod: 1.15,
        rim: 1.12, sat: 1.50, lift: 0.026, edr: 1.62, innerShadow: 0.18, outerStroke: 0.16,
        tintDark: 'rgba(22, 26, 40, 0.22)', tintLight: 'rgba(255, 255, 255, 0.22)',
    },
};

// =============================================================================
// 4B. Physical Material Gene Axis (Style Constitution Layer 2)
// Controls BOTH Liquid Glass shaders AND all 21 UI Controls (surface, border, radii, squircleN)!
// =============================================================================
export const materialProfiles = {
    liquid: {
        id: 'liquid',
        name: 'Liquid Glass',
        label: '水滴玻璃',
        metaphor: '表面张力水滴 · 圆弧凸面 · 流体融合',
        profileMode: 0,
        frostGrain: 0,
        zeroDispersion: false,
        allowMerge: true,
        allowSquish: true,
        blurMul: 1.0,
        refractMul: 1.0,
        bevelMul: 1.0,
        rimMul: 1.0,
        satMul: 1.0,
        radiusScale: 1.0,
        pillScale: 1.0,
        squircleN: 4.0,
        borderWidth: 0.75,
        overrideDark: null,
        overrideLight: null,
    },
    crystal: {
        id: 'crystal',
        name: 'Faceted Crystal',
        label: '切面晶体',
        metaphor: '切割宝石 / 光学棱镜 · 双段斜切 · 冰晶锐边',
        profileMode: 1,
        frostGrain: 0,
        zeroDispersion: false,
        allowMerge: false,
        allowSquish: false,
        blurMul: 0.42,
        refractMul: 1.25,
        bevelMul: 1.15,
        rimMul: 1.42,
        satMul: 1.10,
        radiusScale: 0.48,
        pillScale: 0.38,
        squircleN: 2.3,
        borderWidth: 1.15,
        overrideDark: {
            surface: 'rgba(16, 30, 56, 0.30)',
            surfaceStrong: 'rgba(20, 38, 68, 0.54)',
            recessed: 'rgba(14, 26, 48, 0.42)',
            border: 'rgba(165, 230, 255, 0.48)',
            divider: 'rgba(165, 230, 255, 0.20)',
            accent: '#38E8FF',
            trackSoft: 'rgba(56, 232, 255, 0.20)',
        },
        overrideLight: {
            surface: 'rgba(240, 250, 255, 0.56)',
            surfaceStrong: 'rgba(245, 252, 255, 0.78)',
            recessed: 'rgba(214, 236, 252, 0.62)',
            border: 'rgba(56, 175, 255, 0.52)',
            divider: 'rgba(24, 118, 188, 0.16)',
            accent: '#0095FF',
            trackSoft: 'rgba(0, 149, 255, 0.16)',
        },
    },
    opal: {
        id: 'opal',
        name: 'Frosted Opal',
        label: '温润玉石',
        metaphor: '磨砂陶瓷 / 半透玉石 · 宽缓坡面 · 奶油微磨砂',
        profileMode: 2,
        frostGrain: 7,
        zeroDispersion: true,
        allowMerge: true,
        allowSquish: false,
        blurMul: 1.52,
        refractMul: 0.58,
        bevelMul: 1.35,
        rimMul: 0.72,
        satMul: 0.88,
        radiusScale: 1.22,
        pillScale: 1.0,
        squircleN: 4.8,
        borderWidth: 0.85,
        overrideDark: {
            surface: 'rgba(42, 46, 52, 0.76)',
            surfaceStrong: 'rgba(52, 56, 62, 0.88)',
            recessed: 'rgba(34, 38, 44, 0.78)',
            border: 'rgba(245, 236, 220, 0.24)',
            divider: 'rgba(245, 236, 220, 0.12)',
            accent: '#6EE7B7',
            trackSoft: 'rgba(245, 236, 220, 0.15)',
        },
        overrideLight: {
            surface: 'rgba(252, 249, 242, 0.84)',
            surfaceStrong: 'rgba(255, 253, 248, 0.94)',
            recessed: 'rgba(238, 234, 224, 0.82)',
            border: 'rgba(255, 252, 245, 0.92)',
            divider: 'rgba(90, 82, 68, 0.11)',
            accent: '#10B981',
            trackSoft: 'rgba(16, 185, 129, 0.14)',
        },
    },
    acrylic: {
        id: 'acrylic',
        name: 'Precision Acrylic',
        label: '精密光学',
        metaphor: '相机镜头 / 工业亚克力 · 极窄切角 · 1px 金属细边',
        profileMode: 3,
        frostGrain: 0,
        zeroDispersion: true,
        allowMerge: false,
        allowSquish: false,
        blurMul: 0.95,
        refractMul: 0.45,
        bevelMul: 0.40,
        rimMul: 1.25,
        satMul: 0.86,
        radiusScale: 0.28,
        pillScale: 0.24,
        squircleN: 2.1,
        borderWidth: 1.0,
        overrideDark: {
            surface: 'rgba(20, 22, 26, 0.74)',
            surfaceStrong: 'rgba(28, 30, 36, 0.88)',
            recessed: 'rgba(36, 38, 44, 0.78)',
            border: 'rgba(220, 226, 238, 0.36)',
            divider: 'rgba(220, 226, 238, 0.14)',
            accent: '#F59E0B',
            trackSoft: 'rgba(220, 226, 238, 0.14)',
        },
        overrideLight: {
            surface: 'rgba(246, 247, 250, 0.82)',
            surfaceStrong: 'rgba(252, 252, 254, 0.94)',
            recessed: 'rgba(226, 229, 236, 0.82)',
            border: 'rgba(40, 46, 58, 0.24)',
            divider: 'rgba(40, 46, 58, 0.12)',
            accent: '#EA580C',
            trackSoft: 'rgba(40, 46, 58, 0.10)',
        },
    },
    vinyl: {
        id: 'vinyl',
        name: 'Soft Vinyl Macaron',
        label: '搪胶马卡龙',
        metaphor: '亚克力展示罩 × 细哑光软胶 · 左上宽柔光 · 暖紫接地影 · Q 弹回弹',
        profileMode: 4,
        frostGrain: 8,
        zeroDispersion: true,
        allowMerge: true,
        allowSquish: true,
        blurMul: 1.25,
        refractMul: 0.48,
        bevelMul: 1.22,
        rimMul: 0.86,
        satMul: 1.08,
        radiusScale: 1.15,
        pillScale: 1.0,
        squircleN: 4.5,
        borderWidth: 1.0,
        overrideDark: {
            surface: 'rgba(44, 35, 58, 0.72)',
            surfaceStrong: 'rgba(58, 46, 76, 0.88)',
            recessed: 'rgba(33, 26, 42, 0.82)',
            border: 'rgba(196, 190, 243, 0.30)',
            divider: 'rgba(196, 190, 243, 0.14)',
            accent: '#C4BEF3',
            trackSoft: 'rgba(196, 190, 243, 0.18)',
        },
        overrideLight: {
            surface: 'rgba(252, 251, 249, 0.86)',
            surfaceStrong: 'rgba(255, 255, 255, 0.95)',
            recessed: 'rgba(233, 230, 247, 0.80)',
            border: 'rgba(233, 227, 236, 0.95)',
            divider: 'rgba(98, 91, 112, 0.14)',
            accent: '#6A4FDE',
            trackSoft: 'rgba(106, 79, 222, 0.14)',
        },
    },
};

let _activeMaterialId = 'liquid';
export function setActiveMaterial(id) {
    if (materialProfiles[id]) {
        _activeMaterialId = id;
        globalThis.__valdiActiveSquircleN = materialProfiles[id].squircleN;
    }
}
export function getActiveMaterial(id) {
    return materialProfiles[id || _activeMaterialId] || materialProfiles.liquid;
}

// =============================================================================
// 4C. Subsurface Backlight Excitation Tokens (Controllable Keynote Backlit Glass!)
// =============================================================================
export const backlightLevels = {
    off: 0.0,
    subtle: 0.48,
    vivid: 0.90,
    supernova: 1.42,
};
let _activeBacklight = 'vivid';
export function setActiveBacklight(level) {
    if (typeof level === 'boolean') _activeBacklight = level ? 'vivid' : 'off';
    else if (backlightLevels[level] !== undefined) _activeBacklight = level;
}
export function getActiveBacklight() {
    return backlightLevels[_activeBacklight] ?? 0.90;
}
export function getActiveBacklightName() {
    return _activeBacklight;
}

// =============================================================================
// 5. Continuous-Curvature Radii (Material-Reactive!), Spacing, Elevation & Motion Tokens
// =============================================================================
const BASE_RADII = {
    xs: 6,
    sm: 8,
    md: 14,
    lg: 19,
    group: 22,
    tile: 22,
    sidebar: 26,
    pill: 28,
    card: 30,
    alert: 30,
    tabbar: 31,
};

export const radii = {
    get xs()      { return Math.max(2, Math.round(BASE_RADII.xs * getActiveMaterial().radiusScale)); },
    get sm()      { return Math.max(3, Math.round(BASE_RADII.sm * getActiveMaterial().radiusScale)); },
    get md()      { return Math.max(4, Math.round(BASE_RADII.md * getActiveMaterial().radiusScale)); },
    get lg()      { return Math.max(5, Math.round(BASE_RADII.lg * getActiveMaterial().radiusScale)); },
    get group()   { return Math.max(6, Math.round(BASE_RADII.group * getActiveMaterial().radiusScale)); },
    get tile()    { return Math.max(6, Math.round(BASE_RADII.tile * getActiveMaterial().radiusScale)); },
    get sidebar() { return Math.max(8, Math.round(BASE_RADII.sidebar * getActiveMaterial().radiusScale)); },
    get pill()    { return Math.max(6, Math.round(BASE_RADII.pill * getActiveMaterial().pillScale)); },
    get card()    { return Math.max(8, Math.round(BASE_RADII.card * getActiveMaterial().radiusScale)); },
    get alert()   { return Math.max(8, Math.round(BASE_RADII.alert * getActiveMaterial().radiusScale)); },
    get tabbar()  { return Math.max(8, Math.round(BASE_RADII.tabbar * getActiveMaterial().pillScale)); },
};

export const space = {
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 20,
    xxl: 24,
};

export const elevation = {
    thumb:  'complex 0 1 4 rgba(20, 20, 30, 0.14)',
    knob:   'complex 0 2 6 rgba(20, 20, 30, 0.16)',
    tabbar: 'complex 0 8 24 rgba(20, 20, 30, 0.12)',
    sheet:  'complex 0 12 32 rgba(20, 20, 30, 0.22)',
    dialog: 'complex 0 14 45 rgba(22, 22, 29, 0.24)',
};

export const motion = {
    pressFast:     { duration: 0.08 },
    press:         { duration: 0.10 },
    pressSlow:     { duration: 0.14 },
    sliderSnap:    { duration: 0.16 },
    toggle:        { duration: 0.20 },
    overlay:       { duration: 0.22 },
    springSegment: { stiffness: 320, damping: 28 },
    springSheet:   { stiffness: 340, damping: 34 },
    springNav:     { stiffness: 360, damping: 32 },
    springTabBar:  { stiffness: 580, damping: 34 },
};

// =============================================================================
// 6. Typography Tokens
// =============================================================================
export const type = {
    display:     systemSemiboldFont(34),
    title:       systemSemiboldFont(21),
    section:     systemSemiboldFont(17),
    body:        systemFont(17),
    button:      systemSemiboldFont(16),
    subhead:     systemSemiboldFont(15),
    label:       systemSemiboldFont(14),
    detail:      systemFont(13),
    caption:     systemFont(12),
    micro:       systemFont(10),
    microBold:   systemSemiboldFont(10),
    calcDisplay: systemFont(40),
    calcKey:     systemSemiboldFont(18),
};
