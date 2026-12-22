import { __v, Component } from '../valdi_core_shim.mjs';
import { GlassPanel } from './GlassPanel.js';
import { IconBadge } from './IconBadge.js';
import { SegmentedControl } from './SegmentedControl.js';
import { getActiveMaterial, materialProfiles, radii, space, themeTokens, type } from './tokens.js';

const DENSE_LINES = [
    'G2 Continuous SDF · |∇d| ≈ 1.0 · Eikonal Invariant · Supercircle 1.528665x',
    'Linear RGB + Premultiplied Alpha · C_out = C_src + C_dst(1 - α_src) · TPDF',
    '13-Tap Jimenez/Karis Anti-Firefly Downsample · Mip 0→1 Energy Conservation',
    'Refraction-Coupled LOD · d_eff = d + disp · Zero Center Distortion Check',
    'Uniform Control Flow · fwidth(dist) Before Discard · WGSL Dawn/Metal/VK1.1',
];

/**
 * Style Constitution Layer 3: 4-Extreme-Background Material Stress Test.
 * Verifies any physical material theme simultaneously against Pure White, Pure Black,
 * Dense High-Contrast Text, and Vivid Saturated Gradient backdrops.
 */
export class MaterialStressTest extends Component {
    renderQuadrant({ title, subtitle, bg, bg2, isLightBg, denseText, vividOrbs, materialId, dark }) {
        const ink = isLightBg ? '#141622' : '#FFFFFF';
        const sub = isLightBg ? 'rgba(20, 22, 34, 0.68)' : 'rgba(235, 242, 255, 0.78)';
        const mat = getActiveMaterial(materialId);

        __v('view', {
            flexGrow: 1,
            flexBasis: 280,
            minWidth: 260,
            height: 204,
            borderRadius: radii.group,
            backgroundColor: bg,
            backgroundColor2: bg2 || bg,
            gradientAngle: 0.785,
            borderWidth: 0.75,
            borderColor: isLightBg ? 'rgba(20, 24, 40, 0.14)' : 'rgba(255, 255, 255, 0.20)',
            padding: space.lg,
            justifyContent: 'center',
            alignItems: 'center',
            slowClipping: true,
        }, () => {
            if (denseText) {
                __v('view', { position: 'absolute', top: 10, left: 12, right: 12, bottom: 10, gap: 6, accessibilityNavigation: 'ignored' }, () => {
                    DENSE_LINES.forEach((line, idx) => {
                        __v('label', { key: `dl-${idx}`, value: line, font: type.caption, color: isLightBg ? '#111827' : '#F8FAFC', numberOfLines: 1 });
                    });
                });
            }
            if (vividOrbs) {
                __v('view', { position: 'absolute', top: -24, left: -16, width: 128, height: 128, borderRadius: 64, backgroundColor: '#22C55E', opacity: 0.90 });
                __v('view', { position: 'absolute', bottom: -28, right: -12, width: 140, height: 140, borderRadius: 70, backgroundColor: '#EC4899', opacity: 0.88 });
                __v('view', { position: 'absolute', top: 36, right: 44, width: 88, height: 88, borderRadius: 44, backgroundColor: '#FACC15', opacity: 0.86 });
            }

            // Glass Specimen Panel (nested: false so each quadrant captures its own exact backdrop!)
            __v(GlassPanel, {
                variant: 'card',
                material: materialId,
                dark: !isLightBg,
                nested: false,
                width: '100%',
                height: 118,
                borderRadius: radii.sidebar,
                padding: 14,
                justifyContent: 'space-between',
            }, () => {
                __v('view', { flexDirection: 'row', alignItems: 'center', gap: 10 }, () => {
                    __v(IconBadge, { icon: 'sparkle', tone: vividOrbs ? 'coral' : denseText ? 'violet' : isLightBg ? 'sky' : 'emerald', size: 28, glow: !isLightBg, dark: !isLightBg });
                    __v('view', { flexGrow: 1, flexShrink: 1, gap: 2 }, () => {
                        __v('label', { value: title, font: type.subhead, color: ink, numberOfLines: 1 });
                        __v('label', { value: subtitle, font: type.caption, color: sub, numberOfLines: 1 });
                    });
                });
                __v('label', {
                    value: `${mat.name} · profile=${mat.profileMode} · grain=${mat.frostGrain} · ${mat.zeroDispersion ? '0-disp' : 'prism'}`,
                    font: type.microBold,
                    color: sub,
                    numberOfLines: 1,
                });
            });
        });
    }

    onRender() {
        const { theme = 'aurora', dark = true, material = 'liquid', onMaterialChange } = this.viewModel;
        const c = themeTokens(theme);
        const mat = getActiveMaterial(material);

        __v('view', { gap: space.lg }, () => {
            // Material Gene Switcher + Physical Spec Readout
            __v('view', { gap: 8 }, () => {
                __v('label', { value: '物理介质基因切换（PHYSICAL MATERIAL GENE）', color: c.muted, font: type.detail, marginLeft: space.lg });
                __v(SegmentedControl, {
                    id: 'stress-material-switch',
                    label: '物理介质主题',
                    value: material,
                    dark,
                    options: [
                        { id: 'liquid',  title: materialProfiles.liquid.label },
                        { id: 'crystal', title: materialProfiles.crystal.label },
                        { id: 'opal',    title: materialProfiles.opal.label },
                        { id: 'acrylic', title: materialProfiles.acrylic.label },
                        { id: 'vinyl',   title: materialProfiles.vinyl.label },
                    ],
                    onChange: (nextMat) => onMaterialChange && onMaterialChange(nextMat),
                });
                __v('label', { value: mat.metaphor, color: c.muted, font: type.detail, marginLeft: space.lg });
            });

            // 2x2 Extreme Background Stress Grid
            __v('view', { flexDirection: 'row', flexWrap: 'wrap', gap: 14 }, () => {
                this.renderQuadrant({
                    title: '1. 纯白底（Pure White）',
                    subtitle: '检验边界轮廓、Holding Tone 与防脏灰',
                    bg: '#FFFFFF',
                    isLightBg: true,
                    materialId: material,
                    dark,
                });
                this.renderQuadrant({
                    title: '2. 纯黑底（Pure Black）',
                    subtitle: '检验 1px 菲涅尔高光与轮廓可见性',
                    bg: '#000000',
                    isLightBg: false,
                    materialId: material,
                    dark,
                });
                this.renderQuadrant({
                    title: '3. 密排高对比小字（Dense Text）',
                    subtitle: '检验中心零畸变可读性与 Karis 抗闪烁',
                    bg: dark ? '#0F172A' : '#F8FAFC',
                    isLightBg: !dark,
                    denseText: true,
                    materialId: material,
                    dark,
                });
                this.renderQuadrant({
                    title: '4. 高饱和渐变（Vivid Gradient）',
                    subtitle: '检验透光阴影、Edge Bleed 与保色相限幅',
                    bg: '#2563EB',
                    bg2: '#7C3AED',
                    isLightBg: false,
                    vividOrbs: true,
                    materialId: material,
                    dark,
                });
            });
        });
    }
}
