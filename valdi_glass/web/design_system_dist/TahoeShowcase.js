import { __v, StatefulComponent } from '../valdi_core_shim.mjs';
import { GlassPanel } from './GlassPanel.js';
import { GlassGroup } from './GlassGroup.js';
import { IconBadge } from './IconBadge.js';
import { IntelligenceGlow } from './IntelligenceGlow.js';
import { JfaGlass } from './JfaGlass.js';
import { MorphingPill } from './MorphingPill.js';
import { InteractiveGlassSheet } from './InteractiveGlassSheet.js';
import { Button } from './Button.js';
import { Slider } from './Slider.js';
import { radii, space, themeTokens, trafficLights, type } from './tokens.js';
import { triggerHaptic } from './haptics.js';

const CALC_ROWS = [
    [
        { label: 'AC', kind: 'fn' },
        { label: '+/-', kind: 'fn' },
        { label: '%', kind: 'fn' },
        { label: '÷', kind: 'op' },
    ],
    [
        { label: '7', kind: 'num' },
        { label: '8', kind: 'num' },
        { label: '9', kind: 'num' },
        { label: '×', kind: 'op' },
    ],
    [
        { label: '4', kind: 'num' },
        { label: '5', kind: 'num' },
        { label: '6', kind: 'num' },
        { label: '−', kind: 'op' },
    ],
    [
        { label: '1', kind: 'num' },
        { label: '2', kind: 'num' },
        { label: '3', kind: 'num' },
        { label: '+', kind: 'op' },
    ],
    [
        { label: '0', kind: 'num', wide: true },
        { label: '.', kind: 'num' },
        { label: '=', kind: 'op' },
    ],
];

function formatCalc(val) {
    if (!Number.isFinite(val)) return 'Error';
    const str = String(Math.round(val * 1e6) / 1e6);
    const [intPart, decPart] = str.split('.');
    const formatted = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    return decPart !== undefined ? `${formatted}.${decPart}` : formatted;
}

/**
 * macOS 26 Tahoe Liquid Glass Showcase — 100% token-driven using
 * <MorphingPill>, <InteractiveGlassSheet>, <GlassPanel>, <GlassGroup>, <IconBadge>.
 */
export class TahoeShowcase extends StatefulComponent {
    state = {
        wifiOn: true,
        airdropOn: true,
        brightness: 72,
        morphGap: 8,
        calcDisplay: '1,024',
        calcAcc: null,
        calcOp: null,
        calcFresh: true,
        pillX: 168,
        pillY: 112,
        pillBaseX: 168,
        pillBaseY: 112,
        pillVelX: 0,
        pillVelY: 0,
        glassSheetOpen: false,
    };

    onCalcKey(key) {
        triggerHaptic('light');
        const { calcDisplay, calcAcc, calcOp, calcFresh } = this.state;
        const cur = parseFloat(calcDisplay.replace(/,/g, '')) || 0;
        if (key === 'AC') {
            this.setState({ calcDisplay: '0', calcAcc: null, calcOp: null, calcFresh: true });
            return;
        }
        if (key === '+/-') {
            this.setState({ calcDisplay: formatCalc(-cur) });
            return;
        }
        if (key === '%') {
            this.setState({ calcDisplay: formatCalc(cur / 100) });
            return;
        }
        if (['÷', '×', '−', '+'].includes(key)) {
            this.setState({ calcAcc: cur, calcOp: key, calcFresh: true });
            return;
        }
        if (key === '=') {
            if (calcAcc !== null && calcOp) {
                let res = cur;
                if (calcOp === '+') res = calcAcc + cur;
                else if (calcOp === '−') res = calcAcc - cur;
                else if (calcOp === '×') res = calcAcc * cur;
                else if (calcOp === '÷') res = cur === 0 ? NaN : calcAcc / cur;
                this.setState({ calcDisplay: formatCalc(res), calcAcc: null, calcOp: null, calcFresh: true });
            }
            return;
        }
        if (key === '.') {
            if (calcFresh) {
                this.setState({ calcDisplay: '0.', calcFresh: false });
            } else if (!calcDisplay.includes('.')) {
                this.setState({ calcDisplay: calcDisplay + '.' });
            }
            return;
        }
        const raw = calcFresh || calcDisplay === '0' ? key : (calcDisplay.replace(/,/g, '') + key);
        if (raw.length > 10) return;
        const num = parseFloat(raw);
        this.setState({
            calcDisplay: raw.includes('.') ? raw : formatCalc(num),
            calcFresh: false,
        });
    }

    renderControlCenter(dark, c) {
        const { wifiOn, airdropOn, brightness } = this.state;

        const ccBacklights = [];
        if (wifiOn) ccBacklights.push({ x: 8, y: 34, w: 176, h: 210, color: '#00D4FF', blur: 52, opacity: 0.95, hdr: 1.75 });
        if (airdropOn) ccBacklights.push({ x: 150, y: 24, w: 150, h: 170, color: '#00F5C4', blur: 52, opacity: 0.88, hdr: 1.65 });
        ccBacklights.push({ x: 14, y: 220, w: 280, h: 120, color: '#38BDF8', blur: 54, opacity: 0.78, hdr: 1.55 });
        ccBacklights.push({ x: 12, y: 185, w: 120, h: 110, color: '#FF4D94', blur: 48, opacity: 0.72, hdr: 1.55 });

        __v(GlassPanel, {
            variant: 'card',
            dark,
            width: 312,
            padding: space.xl,
            gap: 14,
            borderRadius: radii.card,
            backlights: ccBacklights,
        }, () => {
            __v('view', { gap: 3 }, () => {
                __v('label', { value: 'Valdi-Glass WebGPU', font: type.title, color: c.ink });
                __v('label', { value: 'WGSL SSOT · OKLab Mesh · Liquid Glass', font: type.detail, color: c.muted });
            });

            __v(GlassGroup, { nested: true, flexDirection: 'row', gap: 10 }, () => {
                __v(GlassPanel, {
                    variant: 'tile',
                    dark,
                    nested: true,
                    flexGrow: 1,
                    flexBasis: 0,
                    height: 98,
                    padding: 14,
                    justifyContent: 'space-between',
                    tint: wifiOn ? c.tileWifiOn : c.tileOff,
                    onTap: () => { triggerHaptic('light'); this.setState({ wifiOn: !wifiOn }); },
                }, () => {
                    __v(IconBadge, { icon: 'sparkle', tone: wifiOn ? 'sky' : 'muted', size: 28, glow: wifiOn, dark });
                    __v('view', { gap: 2 }, () => {
                        __v('label', { value: 'Wi-Fi', font: type.subhead, color: c.ink });
                        __v('label', { value: wifiOn ? 'Tahoe-5G' : 'Off', font: type.caption, color: c.muted });
                    });
                });

                __v(GlassPanel, {
                    variant: 'tile',
                    dark,
                    nested: true,
                    flexGrow: 1,
                    flexBasis: 0,
                    height: 98,
                    padding: 14,
                    justifyContent: 'space-between',
                    tint: airdropOn ? c.tileAirDropOn : c.tileOff,
                    onTap: () => { triggerHaptic('light'); this.setState({ airdropOn: !airdropOn }); },
                }, () => {
                    __v(IconBadge, { icon: 'check', tone: airdropOn ? 'emerald' : 'muted', size: 28, glow: airdropOn, dark });
                    __v('view', { gap: 2 }, () => {
                        __v('label', { value: 'AirDrop', font: type.subhead, color: c.ink });
                        __v('label', { value: airdropOn ? 'Contacts Only' : 'Off', font: type.caption, color: c.muted });
                    });
                });
            });

            __v('view', {
                flexDirection: 'row',
                alignItems: 'center',
                gap: space.md,
                padding: space.md,
                borderRadius: radii.group,
                backgroundColor: c.insetCard,
                borderWidth: 0.75,
                borderColor: c.insetBorder,
            }, () => {
                __v(IconBadge, { icon: 'sunMax', tone: 'coral', size: 52, radius: radii.md, glow: true, dark });
                __v('view', { flexGrow: 1, flexShrink: 1, gap: 3 }, () => {
                    __v('label', { value: 'Tahoe Sunset', font: type.subhead, color: c.ink });
                    __v('label', { value: 'Continuous Squircle · WGSL', font: type.caption, color: c.muted });
                });
            });

            __v('view', { gap: 6 }, () => {
                __v('view', {
                    height: 38,
                    borderRadius: radii.lg,
                    backgroundColor: c.sliderWell,
                    borderWidth: 0.75,
                    borderColor: c.sliderWellBorder,
                    padding: 3,
                    justifyContent: 'center',
                }, () => {
                    const fillPct = `${Math.max(28, brightness)}%`;
                    __v('view', {
                        width: fillPct,
                        height: 32,
                        borderRadius: radii.lg - 3,
                        backgroundColor: c.sliderFill,
                        paddingLeft: 14,
                        justifyContent: 'center',
                    }, () => {
                        __v('label', { value: `WebGPU  120 FPS · ${brightness}%`, font: type.label, color: c.sliderFillInk, numberOfLines: 1 });
                    });
                });
                __v(Slider, {
                    id: 'tahoe-brightness',
                    label: '显示亮度',
                    value: brightness,
                    min: 20,
                    max: 100,
                    step: 1,
                    dark,
                    onChange: (v) => this.setState({ brightness: v }),
                });
            });
        });
    }

    renderCalculator(dark, c) {
        const { calcDisplay, calcOp } = this.state;
        const calcBacklights = [
            // Iconic vertical backlit neon orange column behind ÷ × − + = operators
            { x: 196, y: 96, w: 66, h: 300, color: '#FF8C00', blur: 44, opacity: 0.98, hdr: 1.85 },
            { x: 16,  y: 26, w: 190, h: 96, color: '#2563EB', blur: 52, opacity: 0.82, hdr: 1.65 },
        ];
        __v(GlassPanel, {
            variant: 'cardDeep',
            dark,
            width: 280,
            padding: 18,
            gap: space.md,
            borderRadius: radii.card,
            backlights: calcBacklights,
        }, () => {
            __v('view', { flexDirection: 'row', alignItems: 'center', gap: space.sm }, () => {
                __v('view', { width: 12, height: 12, borderRadius: radii.xs, backgroundColor: trafficLights.close });
                __v('view', { width: 12, height: 12, borderRadius: radii.xs, backgroundColor: trafficLights.minimize });
                __v('view', { width: 12, height: 12, borderRadius: radii.xs, backgroundColor: trafficLights.zoom });
            });

            __v('view', { height: 54, justifyContent: 'flex-end', alignItems: 'flex-end', paddingRight: space.xs }, () => {
                __v('label', { value: calcDisplay, font: type.calcDisplay, color: c.ink, textAlign: 'right', numberOfLines: 1 });
            });

            __v('view', { gap: 9 }, () => {
                CALC_ROWS.forEach((row, rIdx) => {
                    __v('view', { key: `cr-${rIdx}`, flexDirection: 'row', gap: 9 }, () => {
                        row.forEach((btn) => {
                            const isOpActive = btn.kind === 'op' && calcOp === btn.label;
                            const bg = btn.kind === 'op'
                                ? (isOpActive ? c.onAccent : c.calcOpBg)
                                : btn.kind === 'fn' ? c.calcFnBg : c.calcNumBg;
                            const fg = btn.kind === 'op'
                                ? (isOpActive ? c.calcOpBg : c.onAccent)
                                : c.ink;
                            __v('view', {
                                key: btn.label,
                                flexGrow: btn.wide ? 2 : 1,
                                flexBasis: 0,
                                height: 50,
                                borderRadius: radii.pill,
                                backgroundColor: bg,
                                borderWidth: 0.75,
                                borderColor: btn.kind === 'op' ? c.calcOpBorder : c.calcKeyBorder,
                                alignItems: 'center',
                                justifyContent: 'center',
                                onTap: () => this.onCalcKey(btn.label),
                            }, () => {
                                __v('label', { value: btn.label, font: type.calcKey, color: fg });
                            });
                        });
                    });
                });
            });
        });
    }

    onRender() {
        const { theme = 'aurora', dark = true } = this.viewModel;
        const c = themeTokens(theme);
        const { morphGap, pillX, pillY, pillVelX, pillVelY, glassSheetOpen } = this.state;

        __v('view', { gap: space.xl }, () => {
            // 0. Killer Component #1: MorphingPill + JFA Arbitrary-Shape Star + Rotated AI Halo Badge
            __v('view', { gap: space.sm }, () => {
                __v('label', { value: 'MORPHING PILL 灵动胶囊 & JFA 亚像素任意形状玻璃', color: c.muted, font: type.detail, marginLeft: space.lg });
                __v('view', { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: space.lg, flexWrap: 'wrap' }, () => {
                    __v(JfaGlass, { size: 78 });
                    __v(IntelligenceGlow, { active: true, width: 16, power: 0.85, borderRadius: radii.md, rotation: -0.14 }, () => {
                        __v('view', {
                            width: 64, height: 64, borderRadius: radii.md,
                            backgroundColor: c.surface,
                            borderWidth: c.borderWidth, borderColor: c.border,
                            rotation: -0.14,
                            alignItems: 'center', justifyContent: 'center',
                        }, () => {
                            __v(IconBadge, { icon: 'sparkle', tone: 'brand', size: 36, glow: true, dark });
                        });
                    });
                });
                __v(MorphingPill, { theme, dark });
            });

            // 1. Main Showcase Stage: Control Center + Calculator + Draggable Liquid Squish Pill
            __v('view', { position: 'relative', gap: space.lg }, () => {
                __v('view', { flexDirection: 'row', flexWrap: 'wrap', gap: 18, alignItems: 'flex-start' }, () => {
                    this.renderControlCenter(dark, c);
                    this.renderCalculator(dark, c);
                });

                __v(GlassPanel, {
                    variant: 'floating',
                    dark,
                    position: 'absolute',
                    left: pillX,
                    top: pillY,
                    width: 210,
                    height: 52,
                    borderRadius: radii.sidebar,
                    velX: pillVelX,
                    velY: pillVelY,
                    zIndex: 8,
                    alignItems: 'center',
                    justifyContent: 'center',
                    onDrag: (ev) => {
                        if (ev.state === 0) {
                            this.setState({ pillBaseX: this.state.pillX, pillBaseY: this.state.pillY });
                        } else if (ev.state === 1) {
                            const nx = Math.max(8, Math.min(390, this.state.pillBaseX + ev.deltaX));
                            const ny = Math.max(8, Math.min(350, this.state.pillBaseY + ev.deltaY));
                            this.setState({
                                pillX: nx,
                                pillY: ny,
                                pillVelX: Math.max(-1.0, Math.min(1.0, (ev.velocityX || 0) / 900)),
                                pillVelY: 0,
                            });
                        } else {
                            this.setState({ pillBaseX: this.state.pillX, pillBaseY: this.state.pillY, pillVelX: 0, pillVelY: 0 });
                        }
                    },
                }, () => {
                    __v('label', { value: 'Drag Me · Liquid Squish', font: type.label, color: c.ink });
                });
            });

            // 2. Interactive <GlassGroup> Morphing Pills + Interactive Glass Sheet Launcher
            __v('view', { gap: space.sm }, () => {
                __v('label', { value: 'GLASS GROUP 水滴融合 & 跟手液态抽屉', color: c.muted, font: type.detail, marginLeft: space.lg });
                __v(GlassPanel, {
                    variant: 'cardDeep',
                    dark,
                    padding: space.xl,
                    gap: space.lg,
                    borderRadius: radii.sidebar,
                    backlights: [
                        { x: 16,  y: 8,  w: 280, h: 116, color: '#E11DFF', blur: 54, opacity: 0.96, hdr: 1.80 },
                        { x: 260, y: 12, w: 320, h: 120, color: '#2563EB', blur: 54, opacity: 0.96, hdr: 1.80 },
                    ],
                }, () => {
                    __v('view', { alignItems: 'center', justifyContent: 'center', minHeight: 74 }, () => {
                        __v(GlassGroup, { nested: false, flexDirection: 'row', alignItems: 'center', gap: morphGap }, () => {
                            __v(GlassPanel, {
                                variant: 'capsule',
                                dark,
                                width: 152,
                                height: 54,
                                alignItems: 'center',
                                justifyContent: 'center',
                                onTap: () => { triggerHaptic('light'); this.setState({ morphGap: morphGap < 18 ? 44 : 6 }); },
                            }, () => {
                                __v('label', { value: morphGap < 18 ? 'Liquid Merged' : 'Tap to Merge', font: type.label, color: c.ink });
                            });
                            __v(GlassPanel, {
                                variant: 'capsule',
                                dark,
                                width: 54,
                                height: 54,
                                alignItems: 'center',
                                justifyContent: 'center',
                                onTap: () => { triggerHaptic('light'); this.setState({ morphGap: morphGap < 18 ? 44 : 6 }); },
                            }, () => {
                                __v('label', { value: '+', font: type.title, color: c.ink });
                            });
                        });
                    });
                    __v(Slider, {
                        id: 'tahoe-morph-gap',
                        label: '水滴间距',
                        value: morphGap,
                        min: 2,
                        max: 56,
                        step: 1,
                        dark,
                        onChange: (v) => this.setState({ morphGap: v }),
                    });
                    __v(Button, {
                        id: 'open-interactive-glass-sheet',
                        title: '打开跟手液态玻璃抽屉（Interactive Glass Sheet）',
                        variant: 'primary',
                        dark,
                        onPress: () => this.setState({ glassSheetOpen: true }),
                    });
                });
            });

            glassSheetOpen && __v(InteractiveGlassSheet, {
                id: 'tahoe-glass-sheet',
                title: 'Interactive Glass Sheet',
                message: '按住抽屉向下拖动：模糊 LOD、遮罩透明度与缩放实时跟手线性联动，超过阈值自动关闭。',
                dark,
                actions: [
                    { id: 'share', title: 'AirDrop 分享材质配方', onPress: () => this.setState({ glassSheetOpen: false }) },
                    { id: 'export', title: '导出 tokens.json', onPress: () => this.setState({ glassSheetOpen: false }) },
                ],
                onCancel: () => this.setState({ glassSheetOpen: false }),
            });
        });
    }
}
