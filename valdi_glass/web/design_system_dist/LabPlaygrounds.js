import { __v } from '../valdi_core_shim.mjs';
import { Component } from '../valdi_core_shim.mjs';
import { Banner } from './Banner.js';
import { BentoCard } from './BentoCard.js';
import { Button } from './Button.js';
import { CapsuleCarousel } from './CapsuleCarousel.js';
import { EmptyState } from './EmptyState.js';
import { PageControl } from './PageControl.js';
import { ProgressBar } from './ProgressBar.js';
import { SegmentedControl } from './SegmentedControl.js';
import { SettingsGroup, SettingsRow } from './SettingsGroup.js';
import { Slider } from './Slider.js';
import { Stepper } from './Stepper.js';
import { colorSwatches } from './StyleLabData.js';
import { TabBar } from './TabBar.js';
import { TextField } from './TextField.js';
import { ThumbnailStrip } from './ThumbnailStrip.js';
import { GlassPanel } from './GlassPanel.js';
import { IconBadge } from './IconBadge.js';
import { IntelligenceGlow } from './IntelligenceGlow.js';
import { MaterialStressTest } from './MaterialStressTest.js';
import { TahoeShowcase } from './TahoeShowcase.js';
import { Toggle } from './Toggle.js';
import { badgeGradients, glassMaterials, motion, radii, themeColors, type } from './tokens.js';
/** Renders the Stage + Inspector playground for a selected Style Lab component. */
export class LabPlayground extends Component {
    get c() {
        return themeColors(this.viewModel.state.theme ?? this.viewModel.state.dark);
    }
    stage(title, renderContent) {
        const c = this.c;
        __v("view", { gap: 7 }, () => {
            __v("label", { value: title, color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
            __v("view", { padding: 20, borderRadius: radii.group, squircleN: c.squircleN, backgroundColor: c.surface, borderWidth: c.borderWidth, borderColor: c.border, alignItems: "center", justifyContent: "center", gap: 12 }, () => {
                renderContent();
            });
        });
    }
    inspectorRow(label, right, divider = false) {
        const c = this.c;
        __v("view", {}, () => {
            divider && __v("view", { height: 0.5, marginLeft: 16, backgroundColor: c.border });
            __v("view", { minHeight: 52, paddingLeft: 16, paddingRight: 16, paddingTop: 6, paddingBottom: 6, flexDirection: "row", alignItems: "center", gap: 8 }, () => {
                __v("label", { value: label, font: type.body, color: c.ink, flexGrow: 1, flexShrink: 1 });
                right();
            });
        });
    }
    onRender() {
        const { state, onPatch, onOpenDialog, onOpenSheet } = this.viewModel;
        const c = this.c;
        const dark = state.dark;
        if (state.page === 'tahoe') {
            __v(TahoeShowcase, { theme: state.theme || (dark ? 'aurora' : 'mist'), dark, material: state.material || 'liquid' });
            return;
        }
        if (state.page === 'ai-aura') {
            const auraOn = state.aiAuraOn !== false;
            const auraW = state.aiAuraWidth ?? 20;
            const auraPow = state.aiAuraPower ?? 82;
            __v('view', { gap: 22 }, () => {
                __v('view', { gap: 8 }, () => {
                    __v('label', { value: 'APPLE INTELLIGENCE 流体极光叠加态（点击触发冲击波）', color: c.muted, font: type.detail, marginLeft: 16 });
                    __v('view', { padding: 26, alignItems: 'center', justifyContent: 'center' }, () => {
                        __v(IntelligenceGlow, {
                            active: auraOn,
                            width: auraW,
                            power: auraPow / 100,
                            borderRadius: radii.pill,
                            widthStyle: '100%',
                        }, () => {
                            __v(GlassPanel, {
                                variant: 'capsule',
                                dark,
                                width: 420,
                                height: 64,
                                borderRadius: radii.pill,
                                paddingLeft: 18,
                                paddingRight: 18,
                                flexDirection: 'row',
                                alignItems: 'center',
                                gap: 12,
                            }, () => {
                                __v(IconBadge, { icon: 'sparkle', tone: 'brand', size: 32, glow: true, dark });
                                __v('view', { flexGrow: 1, flexShrink: 1, gap: 2 }, () => {
                                    __v('label', { value: 'Ask Valdi Intelligence…', font: type.section, color: c.ink });
                                    __v('label', { value: 'Tap anywhere to launch EdgeLightFragment2 shockwave', font: type.micro, color: c.muted });
                                });
                            });
                        });
                    });
                });
                __v(SettingsGroup, { title: 'INSPECTOR 极光参数调节', dark: state.theme ?? dark }, () => {
                    this.inspectorRow('激活 AI 流体极光', () => (__v(Toggle, { id: 'lab-ai-on', label: '激活极光', value: auraOn, dark, onChange: (v) => onPatch({ aiAuraOn: v }) })));
                    this.inspectorRow(`光晕宽度（${auraW} pt）`, () => (__v('view', { width: 190 }, () => __v(Slider, { id: 'lab-ai-w', label: '光晕宽度', value: auraW, min: 6, max: 34, step: 1, dark, onChange: (v) => onPatch({ aiAuraWidth: v }) }))), true);
                    this.inspectorRow(`极光能量（${auraPow}%）`, () => (__v('view', { width: 190 }, () => __v(Slider, { id: 'lab-ai-p', label: '极光能量', value: auraPow, min: 0, max: 100, step: 1, dark, onChange: (v) => onPatch({ aiAuraPower: v }) }))), true);
                });
            });
            return;
        }
        if (state.page === 'stress') {
            __v(MaterialStressTest, {
                theme: state.theme || (dark ? 'aurora' : 'mist'),
                dark,
                material: state.material || 'liquid',
                onMaterialChange: (material) => onPatch({ material }),
            });
            return;
        }
        if (state.page === 'foundation') {
            const swatches = colorSwatches(c);
            __v("view", { gap: 20 }, () => {
                __v(SettingsGroup, { title: "\u8BED\u4E49\u8272\u677F\uFF08Color Tokens\uFF09", dark: dark }, () => {
                    swatches.map((s, i) => (__v("view", { key: s.name }, () => {
                        i > 0 && __v("view", { height: 0.5, marginLeft: 16, backgroundColor: c.border });
                        __v("view", { minHeight: 50, paddingLeft: 16, paddingRight: 16, flexDirection: "row", alignItems: "center", gap: 12 }, () => {
                            __v("view", { width: 28, height: 28, borderRadius: 8, backgroundColor: s.value, borderWidth: 0.5, borderColor: c.border });
                            __v("label", { value: s.name, font: type.body, color: c.ink, flexGrow: 1 });
                            __v("label", { value: s.value, font: type.detail, color: c.muted });
                        });
                    })));
                });
                __v("view", { gap: 7 }, () => {
                    __v("label", { value: "Liquid Glass \u6750\u8D28\u4EE4\u724C\uFF08Glass Material Tokens\uFF09", color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
                    __v("view", { height: 128, borderRadius: radii.group, backgroundColor: c.accent, padding: 16, justifyContent: "center", alignItems: "center", slowClipping: true }, () => {
                        __v("view", { position: "absolute", top: -18, left: -12, width: 110, height: 110, borderRadius: 55, backgroundColor: c.success, opacity: 0.85 });
                        __v("view", { position: "absolute", bottom: -24, right: -10, width: 120, height: 120, borderRadius: 60, backgroundColor: c.danger, opacity: 0.75 });
                        __v(GlassPanel, { variant: "capsule", dark, width: "100%", height: 76, borderRadius: radii.sidebar, justifyContent: "center", alignItems: "center" }, () => {
                            __v("label", { value: `Tahoe 26 Liquid Glass · blurLod ${glassMaterials.capsule.blurLod} · refract ${glassMaterials.capsule.refract}`, font: type.section, color: c.ink });
                        });
                    });
                });
                __v(SettingsGroup, { title: "\u5FBD\u7AE0\u6E10\u53D8\u4EE4\u724C\uFF08Badge Gradient Tokens\uFF09", dark: state.theme ?? dark }, () => {
                    __v("view", { padding: 16, flexDirection: "row", flexWrap: "wrap", gap: 10 }, () => {
                        ['brand', 'coral', 'sky', 'emerald', 'amber', 'violet', 'pink', 'teal', 'indigo', 'rose'].forEach(tone => {
                            __v("view", { key: tone, alignItems: "center", gap: 4, width: 52 }, () => {
                                __v(IconBadge, { icon: "sparkle", tone, size: 34, glow: true, dark });
                                __v("label", { value: tone, font: type.micro, color: c.muted });
                            });
                        });
                    });
                });
                __v(SettingsGroup, { title: "\u5706\u89D2\u4E0E\u5F39\u7C27\u52A8\u6548\u4EE4\u724C\uFF08Radii & Motion Tokens\uFF09", dark: state.theme ?? dark }, () => {
                    __v("view", { padding: 16, gap: 6 }, () => {
                        __v("label", { value: `Radii · sm ${radii.sm} · md ${radii.md} · group ${radii.group} · sidebar ${radii.sidebar} · card ${radii.card}`, font: type.detail, color: c.ink });
                        __v("label", { value: `Spring Nav · k=${motion.springNav.stiffness} c=${motion.springNav.damping}  |  TabBar · k=${motion.springTabBar.stiffness} c=${motion.springTabBar.damping}`, font: type.detail, color: c.muted });
                    });
                });
                __v(SettingsGroup, { title: "\u5B57\u9636\u89C4\u8303\uFF08Typography\uFF09", dark: dark }, () => {
                    __v("view", { padding: 16, gap: 8 }, () => {
                        __v("label", { value: "Display \u00B7 34pt Semibold", font: type.display, color: c.ink });
                        __v("label", { value: "Section \u00B7 17pt Semibold", font: type.section, color: c.ink });
                        __v("label", { value: "Body \u00B7 17pt Regular", font: type.body, color: c.ink });
                        __v("label", { value: "Button \u00B7 16pt Semibold", font: type.button, color: c.accent });
                        __v("label", { value: "Detail \u00B7 13pt Regular", font: type.detail, color: c.muted });
                    });
                });
            });
            return;
        }
        if (state.page === 'button') {
            this.stage('PREVIEW STAGE', () => {
                __v(Button, { id: "lab-btn-preview", title: state.btnLongText ? '保存并应用到当前工作区设置' : `操作按钮（已点 ${state.btnClicks} 次）`, variant: state.btnVariant, disabled: state.btnDisabled, dark: dark, onPress: () => onPatch({ btnClicks: state.btnClicks + 1 }) });
            });
            __v("view", { gap: 7 }, () => {
                __v("label", { value: "INSPECTOR \u53C2\u6570\u8C03\u8282", color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
                __v(SegmentedControl, { id: "lab-btn-variant", label: "\u6309\u94AE\u53D8\u4F53", value: state.btnVariant, dark: dark, options: [{ id: 'primary', title: 'Primary' }, { id: 'quiet', title: 'Quiet' }, { id: 'danger', title: 'Danger' }], onChange: v => onPatch({ btnVariant: v }) });
            });
            __v(SettingsGroup, { title: "\u72B6\u6001\u5F00\u5173", dark: dark }, () => {
                this.inspectorRow('禁用态（disabled）', () => (__v(Toggle, { id: "lab-btn-disabled", label: "\u7981\u7528\u6001", value: state.btnDisabled, dark: dark, onChange: btnDisabled => onPatch({ btnDisabled }) })));
                this.inspectorRow('多行长文案', () => (__v(Toggle, { id: "lab-btn-long", label: "\u591A\u884C\u957F\u6587\u6848", value: state.btnLongText, dark: dark, onChange: btnLongText => onPatch({ btnLongText }) })), true);
            });
            return;
        }
        if (state.page === 'toggle-stepper') {
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", flexDirection: "row", justifyContent: "space-around", alignItems: "center" }, () => {
                    __v(Toggle, { id: "toggle-auto-sync", label: "\u793A\u4F8B\u5F00\u5173", value: state.toggleVal, disabled: state.toggleDisabled, dark: dark, onChange: toggleVal => onPatch({ toggleVal }) });
                    __v(Stepper, { id: "stepper-retry", label: "\u793A\u4F8B\u6B65\u8FDB\u5668", value: state.stepperVal, min: 0, max: 10, step: state.stepperStep, disabled: state.toggleDisabled, dark: dark, onChange: stepperVal => onPatch({ stepperVal }) });
                });
                __v("label", { value: `开关：${state.toggleVal ? '开' : '关'} · 数值：${state.stepperVal}`, font: type.detail, color: c.muted });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('禁用态（disabled）', () => (__v(Toggle, { id: "lab-ts-disabled", label: "\u7981\u7528\u6001", value: state.toggleDisabled, dark: dark, onChange: toggleDisabled => onPatch({ toggleDisabled }) })));
                this.inspectorRow('步进器步长（step）', () => (__v(Stepper, { id: "lab-ts-step", label: "\u6B65\u957F", value: state.stepperStep, min: 1, max: 5, dark: dark, onChange: stepperStep => onPatch({ stepperStep }) })), true);
            });
            return;
        }
        if (state.page === 'slider') {
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", gap: 14 }, () => {
                    __v(Slider, { id: "slider-quality", label: "\u4EAE\u5EA6\u8C03\u8282", value: state.sliderVal, min: 0, max: 100, step: state.sliderStep, disabled: state.sliderDisabled, dark: dark, minIcon: state.sliderGlyphs ? 'sunDim' : undefined, maxIcon: state.sliderGlyphs ? 'sunMax' : undefined, onChange: sliderVal => onPatch({ sliderVal }) });
                    __v(ProgressBar, { id: "progress-sync", label: "\u8054\u52A8\u8FDB\u5EA6\u6761", progress: state.sliderVal / 100, detail: `${state.sliderVal}%`, dark: dark });
                });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('显示端点图标（Glyphs）', () => (__v(Toggle, { id: "lab-slider-glyphs", label: "\u7AEF\u70B9\u56FE\u6807", value: state.sliderGlyphs, dark: dark, onChange: sliderGlyphs => onPatch({ sliderGlyphs }) })));
                this.inspectorRow('禁用态（disabled）', () => (__v(Toggle, { id: "lab-slider-disabled", label: "\u7981\u7528\u6001", value: state.sliderDisabled, dark: dark, onChange: sliderDisabled => onPatch({ sliderDisabled }) })), true);
                this.inspectorRow(`步长：${state.sliderStep}`, () => (__v(Stepper, { id: "lab-slider-step", label: "\u6B65\u957F", value: state.sliderStep, min: 1, max: 20, step: 4, dark: dark, onChange: sliderStep => onPatch({ sliderStep }) })), true);
            });
            return;
        }
        if (state.page === 'segmented') {
            const opts = state.segmentCount === 2
                ? [{ id: 'overview', title: '概览' }, { id: 'archive', title: '归档' }]
                : [{ id: 'overview', title: '概览' }, { id: 'activity', title: '活动' }, { id: 'archive', title: '归档' }];
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", gap: 10 }, () => {
                    __v(SegmentedControl, { id: "activity-view", label: "\u5206\u6BB5\u5B9E\u9A8C", value: state.segmentVal, options: opts, disabled: state.segmentDisabled, dark: dark, onChange: segmentVal => onPatch({ segmentVal }) });
                    __v("label", { value: `当前选中：${state.segmentVal}`, font: type.detail, color: c.muted, textAlign: "center" });
                });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('分段数量（2 或 3）', () => (__v(Stepper, { id: "lab-seg-count", label: "\u5206\u6BB5\u6570\u91CF", value: state.segmentCount, min: 2, max: 3, dark: dark, onChange: segmentCount => onPatch({ segmentCount, segmentVal: 'overview' }) })));
                this.inspectorRow('禁用态（disabled）', () => (__v(Toggle, { id: "lab-seg-disabled", label: "\u7981\u7528\u6001", value: state.segmentDisabled, dark: dark, onChange: segmentDisabled => onPatch({ segmentDisabled }) })), true);
            });
            return;
        }
        if (state.page === 'textfield') {
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%" }, () => {
                    __v(TextField, { id: "lab-textfield-preview", label: "\u8F93\u5165\u6837\u4F8B", value: state.tfValue, placeholder: state.tfMode === 'url' ? 'https://api.example.com' : state.tfMode === 'password' ? 'sk-...' : '输入工作区名称', error: state.tfError ? '格式校验未通过，请检查输入内容。' : undefined, hint: "\u652F\u6301\u6E05\u9664\u6309\u94AE\u3001\u9519\u8BEF\u6001\u548C\u53F3\u4FA7\u660E\u6587\u5207\u6362\u3002", clearTitle: "\u6E05\u9664\u8F93\u5165", disabled: state.tfDisabled, dark: dark, contentType: state.tfMode === 'password' ? (state.tfReveal ? 'passwordVisible' : 'password') : state.tfMode === 'url' ? 'url' : 'noSuggestions', rightActionTitle: state.tfMode === 'password' ? (state.tfReveal ? '隐藏' : '显示') : undefined, rightActionDisabled: !state.tfValue, onRightAction: () => onPatch({ tfReveal: !state.tfReveal }), onChange: tfValue => onPatch({ tfValue }) });
                });
            });
            __v("view", { gap: 7 }, () => {
                __v("label", { value: "INSPECTOR \u8F93\u5165\u7C7B\u578B", color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
                __v(SegmentedControl, { id: "lab-tf-mode", label: "\u8F93\u5165\u7C7B\u578B", value: state.tfMode, dark: dark, options: [{ id: 'default', title: '普通文本' }, { id: 'password', title: '密码' }, { id: 'url', title: 'URL' }], onChange: v => onPatch({ tfMode: v }) });
            });
            __v(SettingsGroup, { title: "\u72B6\u6001\u5F00\u5173", dark: dark }, () => {
                this.inspectorRow('显示错误提示', () => (__v(Toggle, { id: "lab-tf-error", label: "\u9519\u8BEF\u63D0\u793A", value: state.tfError, dark: dark, onChange: tfError => onPatch({ tfError }) })));
                this.inspectorRow('禁用态（disabled）', () => (__v(Toggle, { id: "lab-tf-disabled", label: "\u7981\u7528\u6001", value: state.tfDisabled, dark: dark, onChange: tfDisabled => onPatch({ tfDisabled }) })), true);
            });
            return;
        }
        if (state.page === 'tabbar') {
            const items = [
                { id: 'home', title: '概览', icon: 'home' },
                { id: 'inbox', title: '通知', icon: 'inbox', badge: state.tabBadge ? '2' : undefined },
                ...(state.tabCount >= 3 ? [{ id: 'gear', title: '设置', icon: 'gear' }] : []),
                ...(state.tabCount >= 4 ? [{ id: 'more', title: '发现', icon: 'sparkle' }] : []),
            ];
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", gap: 10 }, () => {
                    __v(TabBar, { id: "lab-tabbar-preview", label: "\u5E95\u90E8\u6807\u7B7E\u680F\u9884\u89C8", items: items, value: state.tabVal, dark: dark, onChange: tabVal => onPatch({ tabVal }) });
                    __v("label", { value: `当前激活 Tab：${state.tabVal}`, font: type.detail, color: c.muted, textAlign: "center" });
                });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('Tab 数量（2–4）', () => (__v(Stepper, { id: "lab-tab-count", label: "Tab \u6570\u91CF", value: state.tabCount, min: 2, max: 4, dark: dark, onChange: tabCount => onPatch({ tabCount, tabVal: 'home' }) })));
                this.inspectorRow('显示通知角标（Badge）', () => (__v(Toggle, { id: "lab-tab-badge", label: "\u89D2\u6807", value: state.tabBadge, dark: dark, onChange: tabBadge => onPatch({ tabBadge }) })), true);
            });
            return;
        }
        if (state.page === 'page-control') {
            this.stage('PREVIEW STAGE', () => {
                __v(PageControl, { id: "gallery-pages", label: "\u5206\u9875\u5B9E\u9A8C", count: state.pageCount, current: state.pageCurrent, showBackground: state.pageBg, dark: dark, onChange: pageCurrent => onPatch({ pageCurrent }) });
                __v("label", { value: `第 ${state.pageCurrent + 1} / ${state.pageCount} 页`, font: type.detail, color: c.muted });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('总页数（2–7）', () => (__v(Stepper, { id: "lab-pc-count", label: "\u603B\u9875\u6570", value: state.pageCount, min: 2, max: 7, dark: dark, onChange: pageCount => onPatch({ pageCount, pageCurrent: Math.min(state.pageCurrent, pageCount - 1) }) })));
                this.inspectorRow('显示胶囊底色', () => (__v(Toggle, { id: "lab-pc-bg", label: "\u80F6\u56CA\u5E95\u8272", value: state.pageBg, dark: dark, onChange: pageBg => onPatch({ pageBg }) })), true);
            });
            return;
        }
        if (state.page === 'settings-group') {
            __v(SettingsGroup, { title: "PREVIEW STAGE", dark: dark }, () => {
                __v(SettingsRow, { id: "lab-row-1", title: "\u6A21\u578B\u504F\u597D", detail: state.rowDetail ? 'Claude 4.5' : undefined, selected: state.rowSelected === 'a', dark: dark, onSelect: () => onPatch({ rowSelected: 'a' }) });
                __v(SettingsRow, { id: "lab-row-2", title: "\u901A\u77E5\u63D0\u9192", detail: state.rowDetail ? '仅重要消息' : undefined, selected: state.rowSelected === 'b', divider: true, dark: dark, onSelect: () => onPatch({ rowSelected: 'b' }) });
                __v(SettingsRow, { id: "lab-row-3", title: "\u53EA\u8BFB\u9501\u5B9A\u9879", detail: state.rowDetail ? '无权限' : undefined, disabled: true, divider: true, dark: dark, onSelect: () => { } });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('显示右侧详情值', () => (__v(Toggle, { id: "lab-row-detail", label: "\u8BE6\u60C5\u503C", value: state.rowDetail, dark: dark, onChange: rowDetail => onPatch({ rowDetail }) })));
            });
            return;
        }
        if (state.page === 'banner') {
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%" }, () => {
                    state.bannerShown ? __v(Banner, { id: "gallery-banner", tone: state.bannerTone, title: "\u72B6\u6001\u6A2A\u5E45\u9884\u89C8", message: "\u53EF\u5B9E\u65F6\u5207\u6362\u8BED\u4E49\u8272\u8C03\u3001\u64CD\u4F5C\u6309\u94AE\u4E0E\u5173\u95ED\u6309\u94AE\u3002", actionTitle: state.bannerAction ? '查看' : undefined, onAction: state.bannerAction ? () => onOpenSheet() : undefined, onDismiss: state.bannerDismiss ? () => onPatch({ bannerShown: false }) : undefined, dark: dark }) : __v(Button, { id: "restore-banner", title: "\u6062\u590D\u6A2A\u5E45", variant: "quiet", dark: dark, onPress: () => onPatch({ bannerShown: true }) });
                });
            });
            __v("view", { gap: 7 }, () => {
                __v("label", { value: "INSPECTOR \u8BED\u4E49\u8272\u8C03", color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
                __v(SegmentedControl, { id: "lab-banner-tone", label: "\u8272\u8C03", value: state.bannerTone, dark: dark, options: [
                        { id: 'info', title: 'Info' },
                        { id: 'success', title: 'Success' },
                        { id: 'warning', title: 'Warn' },
                        { id: 'danger', title: 'Danger' },
                    ], onChange: v => onPatch({ bannerTone: v, bannerShown: true }) });
            });
            __v(SettingsGroup, { title: "\u6309\u94AE\u663E\u9690", dark: dark }, () => {
                this.inspectorRow('显示操作按钮', () => (__v(Toggle, { id: "lab-banner-action", label: "\u64CD\u4F5C\u6309\u94AE", value: state.bannerAction, dark: dark, onChange: bannerAction => onPatch({ bannerAction }) })));
                this.inspectorRow('显示关闭按钮', () => (__v(Toggle, { id: "lab-banner-dismiss", label: "\u5173\u95ED\u6309\u94AE", value: state.bannerDismiss, dark: dark, onChange: bannerDismiss => onPatch({ bannerDismiss }) })), true);
            });
            return;
        }
        if (state.page === 'bento-explore') {
            const sampleSlides = [
                { id: 'steady', title: '老好人', summary: '温和靠谱，结论先行', actionLabel: '已注入', highlighted: true, tintBackground: '#F7F5FF' },
                { id: 'goat', title: '极客大神', summary: '果断利落，直击本质', actionLabel: '去注入', tintBackground: '#F2F9FF' },
                { id: 'lol', title: '元气活宝', summary: '幽默敏锐，轻松解压', actionLabel: '去注入', tintBackground: '#FFF4F6' },
                { id: 'draw', title: '抽取新人设', summary: '随机抽卡 · 答题测试', actionLabel: '去抽取', tintBackground: '#FFF8F1' },
            ];
            const sampleThumbs = [
                { id: 'steady', title: '老好人', surfaceColor: '#E7DFFF', badge: '生效' },
                { id: 'goat', title: '极客大神', surfaceColor: '#D6EEFF' },
                { id: 'lol', title: '元气活宝', surfaceColor: '#FFDCE3' },
                { id: 'draw', title: '抽新人设', surfaceColor: '#FFFFFF', actionSlot: true },
            ];
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", gap: 14 }, () => {
                    __v(CapsuleCarousel, { id: "lab-capsule-carousel", label: "\u4EBA\u8BBE\u7126\u70B9\u8F6E\u64AD", slides: sampleSlides, currentIndex: state.bentoSlide, dark: dark, onIndexChange: bentoSlide => onPatch({ bentoSlide }), onAction: (_id, bentoSlide) => onPatch({ bentoSlide }) });
                    __v(ThumbnailStrip, { id: "lab-thumb-strip", label: "\u4EBA\u8BBE\u7F29\u7565\u56FE\u680F", items: sampleThumbs, selectedIndex: state.bentoSlide, dark: dark, onSelect: bentoSlide => onPatch({ bentoSlide }) });
                    __v("view", { width: "100%", flexDirection: "row", gap: 10 }, () => {
                        __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                            __v(BentoCard, { id: "lab-bento-channel", title: "\u901A\u9053", glyph: "channel", status: state.bentoStatus ? '微信 · 飞书' : undefined, dark: dark, onPress: () => { } });
                        });
                        __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                            __v(BentoCard, { id: "lab-bento-manage", title: "\u7BA1\u7406", glyph: "manage", mutedTitle: true, expandable: true, expanded: state.bentoExpanded, dark: dark, onPress: () => onPatch({ bentoExpanded: !state.bentoExpanded }) });
                        });
                    });
                });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('显示卡片轻状态摘要', () => (__v(Toggle, { id: "lab-bento-status", label: "\u8F7B\u72B6\u6001\u6458\u8981", value: state.bentoStatus, dark: dark, onChange: bentoStatus => onPatch({ bentoStatus }) })));
                this.inspectorRow('展开管理折叠状态', () => (__v(Toggle, { id: "lab-bento-expanded", label: "\u5C55\u5F00\u7BA1\u7406", value: state.bentoExpanded, dark: dark, onChange: bentoExpanded => onPatch({ bentoExpanded }) })), true);
            });
            return;
        }
        if (state.page === 'overlays') {
            this.stage('PREVIEW STAGE', () => {
                __v("view", { width: "100%", flexDirection: "row", gap: 10 }, () => {
                    __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                        __v(Button, { id: "lab-open-sheet", title: "\u5F39\u51FA ActionSheet", dark: dark, onPress: onOpenSheet });
                    });
                    __v("view", { flexGrow: 1, flexBasis: 0 }, () => {
                        __v(Button, { id: "lab-open-dialog", title: "\u5F39\u51FA ConfirmDialog", variant: state.overlayDestructive ? 'danger' : 'quiet', dark: dark, onPress: onOpenDialog });
                    });
                });
            });
            __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
                this.inspectorRow('危险操作模式（destructive）', () => (__v(Toggle, { id: "lab-overlay-destructive", label: "\u5371\u9669\u64CD\u4F5C", value: state.overlayDestructive, dark: dark, onChange: overlayDestructive => onPatch({ overlayDestructive }) })));
                this.inspectorRow('显示副标题说明', () => (__v(Toggle, { id: "lab-overlay-message", label: "\u526F\u6807\u9898", value: state.overlayMessage, dark: dark, onChange: overlayMessage => onPatch({ overlayMessage }) })), true);
            });
            return;
        }
        this.stage('PREVIEW STAGE', () => {
            __v("view", { width: "100%" }, () => {
                __v(EmptyState, { id: "gallery-empty", title: "\u6682\u65E0\u81EA\u5B9A\u4E49\u6A21\u677F", description: "\u521B\u5EFA\u6216\u5BFC\u5165 Apple iOS 27 UI Kit \u6A21\u677F\u540E\uFF0C\u5C06\u663E\u793A\u5728\u8FD9\u91CC\u3002", actionTitle: state.emptyAction ? '新建模板' : undefined, dark: dark, onAction: () => onPatch({ pageCurrent: 0 }) });
            });
        });
        __v(SettingsGroup, { title: "INSPECTOR \u53C2\u6570\u8C03\u8282", dark: dark }, () => {
            this.inspectorRow('显示主操作按钮', () => (__v(Toggle, { id: "lab-empty-action", label: "\u4E3B\u64CD\u4F5C\u6309\u94AE", value: state.emptyAction, dark: dark, onChange: emptyAction => onPatch({ emptyAction }) })));
        });
    }
}
