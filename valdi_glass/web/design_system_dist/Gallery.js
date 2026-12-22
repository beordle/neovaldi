import { __v } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { systemSemiboldFont } from '../valdi_core_shim.mjs';
import { ActionSheet } from './ActionSheet.js';
import { Banner } from './Banner.js';
import { Button } from './Button.js';
import { ConfirmDialog } from './ConfirmDialog.js';
import { EmptyState } from './EmptyState.js';
import { Icon } from './Icon.js';
import { IconBadge } from './IconBadge.js';
import { GlassPanel } from './GlassPanel.js';
import { MeshBackdrop } from './MeshBackdrop.js';
import { VariableBlur } from './VariableBlur.js';
import { LabPlayground } from './LabPlaygrounds.js';
import { SegmentedControl } from './SegmentedControl.js';
import { SettingsGroup, SettingsRow } from './SettingsGroup.js';
import { catalogSections } from './StyleLabData.js';
import { TabBar } from './TabBar.js';
import { TextField } from './TextField.js';
import { Toggle } from './Toggle.js';
import { motion, radii, setActiveBacklight, setActiveMaterial, space, themeTokens, type } from './tokens.js';
import { registerHapticHandler, triggerHaptic } from './haptics.js';
const views = [
    { id: 'controls', title: '目录' },
    { id: 'example', title: '示例页面' },
    { id: 'model', title: '模型配置' },
];
const segments = [
    { id: 'overview', title: '概览' },
    { id: 'activity', title: '活动' },
    { id: 'archive', title: '归档' },
];
const modelCategories = [
    { id: 'coding_plan', title: 'Coding Plan' },
    { id: 'api', title: '模型 API' },
    { id: 'custom', title: '自定义' },
];
const segmentContent = {
    overview: { title: '工作区概览', detail: '最近修改的项目和当前成员。',
        items: [{ title: '项目更新', detail: '2 条未读' }, { title: '成员动态', detail: '已读' }] },
    activity: { title: '最近活动', detail: '查看项目更新与成员操作。',
        items: [{ title: '原型草稿已更新', detail: '今天' }, { title: '新增一位成员', detail: '昨天' }] },
    archive: { title: '归档项目', detail: '从归档中查看以前的项目。',
        items: [{ title: '工作区搭建', detail: '已归档' }] },
};
const tabItems = [
    { id: 'controls', title: '目录', icon: 'home' },
    { id: 'example', title: '示例', icon: 'inbox', badge: '2' },
    { id: 'model', title: '模型', icon: 'gear' },
];
export class Gallery extends StatefulComponent {
    onCreate() {
        registerHapticHandler(this.viewModel.onHaptic);
    }
    onViewModelUpdate() {
        registerHapticHandler(this.viewModel.onHaptic);
    }
    state = {
        viewportWidth: 402,
        view: 'controls',
        setting: 'workspace',
        segment: 'overview',
        name: '',
        savedName: 'Studio',
        saved: false,
        confirming: false,
        removed: false,
        sheetOpen: false,
        modelCategory: 'coding_plan',
        modelPrimary: 'Claude 4.5 Sonnet',
        modelApiKey: '',
        revealApiKey: false,
        searchQuery: '',
        pageEntered: true,
        navDirection: 'forward',
        swipeBackX: 0,
        lab: {
            page: 'tahoe',
            theme: 'aurora',
            material: 'liquid',
            illuminated: false,
            dark: true,
            btnVariant: 'primary',
            btnDisabled: false,
            btnLongText: false,
            btnClicks: 0,
            toggleVal: true,
            toggleDisabled: false,
            stepperVal: 2,
            stepperStep: 1,
            sliderVal: 65,
            sliderGlyphs: true,
            sliderDisabled: false,
            sliderStep: 5,
            segmentCount: 3,
            segmentVal: 'overview',
            segmentDisabled: false,
            tfMode: 'default',
            tfValue: '',
            tfError: false,
            tfDisabled: false,
            tfReveal: false,
            tabCount: 3,
            tabBadge: true,
            tabVal: 'home',
            pageCount: 4,
            pageCurrent: 1,
            pageBg: true,
            rowSelected: 'a',
            rowDetail: true,
            bannerTone: 'info',
            bannerAction: true,
            bannerDismiss: true,
            bannerShown: true,
            overlayDestructive: true,
            overlayMessage: true,
            emptyAction: true,
            bentoSlide: 0,
            bentoStatus: true,
            bentoExpanded: false,
        },
    };
    get theme() {
        return this.state.lab.theme || (this.state.lab.dark ? 'aurora' : 'mist');
    }
    get c() {
        return themeTokens(this.theme);
    }
    patchLab(patch) {
        const next = { ...this.state.lab, ...patch };
        if (patch.material !== undefined) {
            setActiveMaterial(patch.material);
            this.viewModel.onMaterialChange?.(patch.material);
        }
        if (patch.theme !== undefined) {
            next.dark = patch.theme !== 'mist';
            this.viewModel.onThemeChange?.(next.dark, patch.theme);
        } else if (patch.dark !== undefined) {
            next.theme = patch.dark ? 'aurora' : 'mist';
            this.viewModel.onThemeChange?.(patch.dark, next.theme);
        }
        this.setState({ lab: next });
    }
    saveName() {
        const name = this.state.name.trim();
        const length = Array.from(name).length;
        if (length < 2 || length > 30) {
            this.setState({ error: '工作区名称需为 2–30 个字符。', saved: false });
            return;
        }
        this.setState({ savedName: name, error: undefined, saved: true });
    }
    navigateWithTransition(patch, direction) {
        this.setState({ ...patch, pageEntered: false, navDirection: direction, swipeBackX: 0 });
        setTimeout(() => {
            if (this.isDestroyed())
                return;
            this.animate(motion.springNav, () => {
                this.setState({ pageEntered: true });
            });
        }, 16);
    }
    popSubpage() {
        const inNotifications = this.state.view === 'example' && this.state.setting === 'notifications';
        if (inNotifications) {
            this.navigateWithTransition({ setting: 'workspace' }, 'back');
            return;
        }
        if (this.state.detailPage) {
            this.navigateWithTransition({ detailPage: undefined }, 'back');
            return;
        }
        this.navigateWithTransition({ view: 'controls' }, 'back');
    }
    openCatalogItem(id, wide) {
        if (id === 'example') {
            this.navigateWithTransition({ view: 'example', setting: 'workspace', detailPage: undefined }, wide ? 'tab' : 'forward');
            return;
        }
        if (id === 'model') {
            this.navigateWithTransition({ view: 'model', detailPage: undefined }, wide ? 'tab' : 'forward');
            return;
        }
        if (wide) {
            this.setState({ view: 'controls', detailPage: undefined, lab: { ...this.state.lab, page: id } });
            return;
        }
        this.navigateWithTransition({ view: 'controls', detailPage: id, lab: { ...this.state.lab, page: id } }, 'forward');
    }
    catalogList(wide) {
        const activeId = this.state.view === 'example' ? 'example'
            : this.state.view === 'model' ? 'model' : this.state.lab.page;
        const dark = this.state.lab.dark;
        const c = this.c;
        const query = this.state.searchQuery.trim().toLowerCase();
        const filtered = catalogSections
            .map(section => ({
            ...section,
            items: query
                ? section.items.filter(item => item.title.toLowerCase().includes(query)
                    || item.subtitle.toLowerCase().includes(query)
                    || item.id.toLowerCase().includes(query))
                : section.items,
        }))
            .filter(section => section.items.length > 0);
        __v(TextField, { id: "catalog-search", label: "\u641C\u7D22\u7EC4\u4EF6\u6216\u89C4\u8303", hideLabel: true, clearTitle: "\u6E05\u9664", placeholder: "\u641C\u7D22\u7EC4\u4EF6\uFF0C\u5982 glass / slider / modal", value: this.state.searchQuery, dark: dark, onChange: searchQuery => this.setState({ searchQuery }) });
        {
            filtered.length === 0 && __v(EmptyState, { id: "catalog-empty", icon: "sparkle", title: "\u672A\u627E\u5230\u5339\u914D\u7EC4\u4EF6", description: "\u8BD5\u8BD5\u641C\u7D22 Button\u3001Glass\u3001TabBar \u6216 \u6E05\u7A7A\u641C\u7D22\u8BCD\u3002", actionTitle: "\u6E05\u7A7A\u641C\u7D22", dark: dark, onAction: () => this.setState({ searchQuery: '' }) });
        }
        {
            filtered.forEach(section => {
                __v(SettingsGroup, { key: section.title, title: section.title, dark: this.theme }, () => {
                    section.items.forEach((item, index) => {
                        const selected = wide && activeId === item.id;
                        const pressing = this.state.pressingCatalogId === item.id;
                        __v("view", { key: item.id }, () => {
                            index > 0 && __v("view", { height: 0.5, marginLeft: 52, backgroundColor: c.divider || c.border });
                            __v("view", { accessibilityId: `catalog-${item.id}`, accessibilityLabel: item.title, accessibilityCategory: "button", accessibilityStateSelected: selected, onTouchStart: () => this.setState({ pressingCatalogId: item.id }), onTouchEnd: () => this.setState({ pressingCatalogId: undefined }), onTap: () => { this.setState({ pressingCatalogId: undefined }); this.openCatalogItem(item.id, wide); }, minHeight: 54, paddingLeft: 12, paddingRight: 12, paddingTop: 8, paddingBottom: 8, flexDirection: "row", alignItems: "center", gap: 11, backgroundColor: selected ? c.trackSoft : pressing ? c.trackSubtle : undefined }, () => {
                                __v(IconBadge, { icon: item.icon, tone: item.tone || 'sky', size: 30, glow: selected, dark });
                                __v("view", { flexGrow: 1, flexShrink: 1, minWidth: 0, gap: 2 }, () => {
                                    __v("label", { value: item.title, font: type.body, color: c.ink, numberOfLines: 1 });
                                    __v("label", { value: item.subtitle, font: type.detail, color: c.muted, numberOfLines: 1 });
                                });
                                !wide && __v(Icon, { name: "chevronRight", size: 15, color: c.disabled });
                            });
                        });
                    });
                });
            });
        }
    }
    groupedList(title) {
        const { setting } = this.state;
        const dark = this.state.lab.dark;
        __v(SettingsGroup, { title: title, dark: dark }, () => {
            __v(SettingsRow, { id: "setting-workspace", title: "\u5DE5\u4F5C\u533A", detail: this.state.savedName, selected: setting === 'workspace', dark: dark, onSelect: () => this.setState({ setting: 'workspace' }) });
            __v(SettingsRow, { id: "setting-notifications", title: "\u901A\u77E5", detail: "\u6D3B\u52A8\u4E0E\u6210\u5458", selected: setting === 'notifications', divider: true, dark: dark, onSelect: () => this.navigateWithTransition({ setting: 'notifications' }, 'forward') });
            __v(SettingsRow, { id: "setting-advanced", title: "\u9AD8\u7EA7\u8BBE\u7F6E", detail: "\u65E0\u7BA1\u7406\u6743\u9650", disabled: true, divider: true, dark: dark, onSelect: () => { } });
        });
    }
    segmentDemo(title) {
        const c = this.c;
        const dark = this.state.lab.dark;
        const content = segmentContent[this.state.segment];
        __v("view", { gap: 7 }, () => {
            __v("label", { value: title, color: c.muted, font: type.detail, marginLeft: 16, accessibilityCategory: "header" });
            __v(SegmentedControl, { id: "activity-view", label: title, value: this.state.segment, options: segments, dark: dark, onChange: segment => this.setState({ segment }) });
        });
        __v("view", { accessibilityStateLiveRegion: true }, () => {
            __v(SettingsGroup, { title: content.title, dark: dark }, () => {
                content.items.forEach((item, index) => {
                    __v("view", { key: item.title }, () => {
                        index > 0 && __v("view", { height: 0.5, marginLeft: 16, backgroundColor: c.border });
                        __v("view", { flexDirection: "row", minHeight: 52, paddingLeft: 16, paddingRight: 16, alignItems: "center", gap: 8 }, () => {
                            __v("label", { value: item.title, font: type.body, color: c.ink, flexGrow: 1, flexShrink: 1 });
                            __v("label", { value: item.detail, font: type.body, color: c.muted });
                        });
                    });
                });
            });
        });
    }
    inputDemo() {
        const state = this.state;
        const c = this.c;
        const dark = state.lab.dark;
        __v("view", { gap: 6 }, () => {
            __v("view", { flexDirection: "row", justifyContent: "space-between", alignItems: "center", paddingLeft: 16, paddingRight: 16 }, () => {
                __v("label", { value: "\u5DE5\u4F5C\u533A\u540D\u79F0", color: c.ink, font: type.section, accessibilityCategory: "header" });
                __v("view", { accessibilityId: "save-name", accessibilityCategory: "button", accessibilityLabel: "\u4FDD\u5B58\u540D\u79F0", minHeight: 44, justifyContent: "center", paddingLeft: 12, onTap: () => this.saveName() }, () => {
                    __v("label", { value: "\u4FDD\u5B58", color: c.accent, font: type.body });
                });
            });
            __v(TextField, { id: "workspace-name", label: "\u5DE5\u4F5C\u533A\u540D\u79F0", value: state.name, error: state.error, hideLabel: true, dark: dark, placeholder: "\u8F93\u5165\u540D\u79F0", hint: "2\u201330 \u4E2A\u5B57\u7B26\uFF0C\u4FDD\u5B58\u540E\u4F1A\u66F4\u65B0\u8BBE\u7F6E\u884C\u3002", clearTitle: "\u6E05\u9664\u5DE5\u4F5C\u533A\u540D\u79F0", onChange: name => this.setState({ name, error: undefined, saved: false }), onSubmit: () => this.saveName() });
            state.saved && __v("label", { value: "\u5DF2\u4FDD\u5B58", marginLeft: 16, color: c.accent, font: type.detail, accessibilityStateLiveRegion: true });
        });
    }
    removalDemo(title) {
        const { removed } = this.state;
        const dark = this.state.lab.dark;
        const c = this.c;
        const id = removed ? 'restore-project' : 'remove-project';
        const onPress = () => removed ? this.setState({ removed: false }) : this.setState({ confirming: true });
        __v(SettingsGroup, { title: title, dark: dark }, () => {
            __v("view", { accessibilityId: id, accessibilityCategory: "button", accessibilityLabel: removed ? '恢复样例' : '移除项目', onTap: onPress, minHeight: 52, alignItems: "center", justifyContent: "center", padding: 12 }, () => {
                __v("label", { value: removed ? '恢复样例' : '移除原型草稿', color: removed ? c.accent : c.danger, font: type.body });
            });
        });
    }
    examplePage() {
        const c = this.c;
        if (this.state.setting === 'workspace') {
            __v("label", { value: "\u5DE5\u4F5C\u533A\u8BBE\u7F6E", color: c.ink, font: type.display, accessibilityCategory: "header" });
            this.inputDemo();
            this.groupedList('偏好设置');
            this.removalDemo('项目');
        }
        else {
            __v("label", { value: "\u901A\u77E5", color: c.ink, font: type.display, accessibilityCategory: "header" });
            this.segmentDemo('通知视图');
        }
    }
    modelPreviewPage() {
        const state = this.state;
        const dark = state.lab.dark;
        const c = this.c;
        const catalogByCategory = {
            coding_plan: [
                { title: 'Claude 4.5 Sonnet', provider: 'Anthropic' },
                { title: 'GPT-5.1 Codex', provider: 'OpenAI' },
                { title: 'Gemini 3 Pro', provider: 'Google' },
            ],
            api: [
                { title: 'DeepSeek-V3.2', provider: 'DeepSeek' },
                { title: 'Qwen3-Coder-Plus', provider: 'Alibaba Cloud' },
                { title: 'GLM-4.7', provider: 'Zhipu AI' },
            ],
            custom: [
                { title: 'Local vLLM · Qwen3-32B', provider: 'Localhost :8000' },
                { title: 'Custom OpenAI Endpoint', provider: 'Self-Hosted' },
            ],
        };
        const models = catalogByCategory[state.modelCategory] ?? catalogByCategory.coding_plan;
        const activeProvider = models.find(m => m.title === state.modelPrimary)?.provider ?? 'OpenCraft';
        __v("label", { value: "\u6A21\u578B\u914D\u7F6E", color: c.ink, font: type.display, accessibilityCategory: "header" });
        __v("view", { padding: 18, gap: 5, borderRadius: radii.group, backgroundColor: dark ? 'rgba(76, 126, 255, 0.20)' : '#EBF0FC' }, () => {
            __v("label", { value: "\u5F53\u524D\u9ED8\u8BA4\u6A21\u578B", color: c.accent, font: systemSemiboldFont(13), accessibilityCategory: "header" });
            __v("label", { value: state.modelPrimary, color: c.ink, font: systemSemiboldFont(24), numberOfLines: 0 });
            __v("label", { value: `${activeProvider} · Mock 预览数据`, color: c.muted, font: type.detail });
        });
        __v(SegmentedControl, { id: "preview-model-category", label: "\u6A21\u578B\u5206\u7C7B", value: state.modelCategory, options: modelCategories, dark: dark, onChange: modelCategory => {
                const list = catalogByCategory[modelCategory] ?? catalogByCategory.coding_plan;
                this.setState({ modelCategory, modelPrimary: list[0].title, modelTested: undefined });
            } });
        __v(SettingsGroup, { title: "\u5DF2\u914D\u7F6E\u6A21\u578B", dark: dark }, () => {
            models.map((item, index) => (__v(SettingsRow, { key: item.title, id: `preview-model-${index}`, title: item.title, detail: state.modelPrimary === item.title ? '主模型' : undefined, selected: state.modelPrimary === item.title, divider: index > 0, dark: dark, onSelect: () => this.setState({ modelPrimary: item.title }) })));
        });
        __v(SettingsGroup, { title: "\u51ED\u636E\u4E0E\u68C0\u6D4B", dark: dark }, () => {
            __v(TextField, { id: "preview-model-key", label: "API Key", value: state.modelApiKey, placeholder: "sk-...", hideLabel: true, inline: true, dark: dark, contentType: state.revealApiKey ? 'passwordVisible' : 'password', autocapitalization: "none", rightActionTitle: state.revealApiKey ? '隐藏' : '显示', rightActionDisabled: !state.modelApiKey, onRightAction: () => this.setState({ revealApiKey: !state.revealApiKey }), onChange: modelApiKey => this.setState({ modelApiKey, modelTested: undefined }) });
            __v("view", { height: 0.5, marginLeft: 16, backgroundColor: c.border });
            __v(SettingsRow, { id: "preview-model-test", title: "\u68C0\u6D4B\u6A21\u578B\u72B6\u6001", divider: false, dark: dark, onSelect: () => this.setState({ modelTested: state.modelApiKey.trim() ? 'success' : 'error' }) });
        });
        {
            state.modelTested && __v(Banner, { id: "preview-model-banner", tone: state.modelTested === 'success' ? 'success' : 'danger', title: state.modelTested === 'success' ? '模型可用性检测通过' : '请先输入 API Key', message: state.modelTested === 'success' ? `${state.modelPrimary} · 142 ms` : 'Mock 校验提示，输入任意字符即可通过。', dark: dark, onDismiss: () => this.setState({ modelTested: undefined }) });
        }
        __v(Button, { id: "preview-model-delete", title: "\u5220\u9664\u5F53\u524D\u6A21\u578B", variant: "danger", dark: dark, onPress: () => this.setState({ deletingModel: state.modelPrimary }) });
    }
    exampleToolbar(wide) {
        const { setting, confirming, sheetOpen, view, detailPage } = this.state;
        const safeTop = this.viewModel.safeAreaTop ?? 0;
        const dark = this.state.lab.dark;
        const c = this.c;
        const inNotifications = view === 'example' && setting === 'notifications';
        const title = inNotifications ? '工作区设置' : 'Style Lab';
        const modalOpen = confirming || sheetOpen || !!this.state.deletingModel;
        __v("view", { class: dark ? 'oc-example-toolbar oc-dark' : 'oc-example-toolbar', position: "absolute", top: 0, left: wide ? 296 : 0, right: 0, zIndex: 4, paddingTop: safeTop, alignItems: "center", opacity: this.state.pageEntered ? 1 : 0, translationY: this.state.pageEntered ? 0 : -6, accessibilityId: "example-toolbar", accessibilityNavigation: modalOpen ? 'ignored' : 'auto' }, () => {
            __v("view", { width: "100%", maxWidth: wide ? 680 : 468, height: 56, paddingLeft: 16, paddingRight: 16, flexDirection: "row", alignItems: "center", justifyContent: "space-between" }, () => {
                __v("glass", { class: "oc-example-back oc-pill-button", accessibilityId: "example-back", accessibilityCategory: "button", accessibilityLabel: `返回 ${title}`, minHeight: 44, borderRadius: radii.pill, paddingLeft: 12, paddingRight: 13, gap: 5, flexDirection: "row", alignItems: "center", glassStyle: "regular", glassTintColor: dark ? 'rgba(28, 28, 32, 0.24)' : 'rgba(255, 255, 255, 0.18)', onTap: () => this.popSubpage() }, () => {
                    __v(Icon, { name: "chevronLeft", size: 18, color: c.ink });
                    __v("label", { value: title, color: c.ink, font: type.button });
                });
                __v("label", { value: "OpenCraft", color: c.muted, font: type.detail });
            });
        });
    }
    renderDetailTitle() {
        const page = this.state.lab.page;
        const c = this.c;
        const item = catalogSections.flatMap(s => s.items).find(i => i.id === page);
        if (!item)
            return;
        __v("view", { gap: 4 }, () => {
            __v("label", { value: item.title, color: c.ink, font: type.display, accessibilityCategory: "header" });
            __v("label", { value: item.subtitle, color: c.muted, font: type.detail });
        });
    }
    renderActivePlayground() {
        __v(LabPlayground, { state: this.state.lab, onPatch: patch => this.patchLab(patch), onOpenDialog: () => this.setState({ confirming: true }), onOpenSheet: () => this.setState({ sheetOpen: true }) });
    }
    renderCompact() {
        const state = this.state;
        const safeTop = this.viewModel.safeAreaTop ?? 0;
        const safeBottom = this.viewModel.safeAreaBottom ?? 0;
        const keyboardHeight = this.viewModel.keyboardHeight ?? 0;
        const c = this.c;
        const dark = state.lab.dark;
        const subpage = !!state.detailPage || (state.view === 'example' && state.setting === 'notifications');
        const isCatalogRoot = state.view === 'controls' && !state.detailPage;
        const modalOpen = state.confirming || state.sheetOpen || !!state.deletingModel;
        const tx = state.pageEntered ? state.swipeBackX : (state.navDirection === 'forward' ? 38 : state.navDirection === 'back' ? -26 : 0);
        const ty = state.pageEntered ? 0 : (state.navDirection === 'tab' ? 8 : 0);
        const swipeOpacity = state.swipeBackX > 0 ? Math.max(0.28, 1 - state.swipeBackX / 360) : 1;
        const pageOpacity = state.pageEntered ? swipeOpacity : (state.navDirection === 'tab' ? 0.65 : 0);
        __v("scroll", { key: state.view === 'example' ? state.setting : (state.detailPage ?? state.view), accessibilityId: "style-lab-content", flexGrow: 1, flexBasis: 0, minHeight: 0, scrollEnabled: !modalOpen, touchEnabled: !modalOpen, accessibilityNavigation: modalOpen ? 'ignored' : 'auto' }, () => {
            __v("view", { width: "100%", maxWidth: 468, alignSelf: "center", paddingLeft: 16, paddingRight: 16, paddingTop: subpage ? safeTop + 68 : safeTop + 20, paddingBottom: Math.max(safeBottom + 104, keyboardHeight + 24), gap: subpage ? 24 : 20, translationX: tx, translationY: ty, opacity: pageOpacity }, () => {
                !subpage && __v("view", { flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 10 }, () => {
                    __v("view", { flexDirection: "row", alignItems: "center", gap: 9 }, () => {
                        __v("view", { width: 26, height: 26, borderRadius: 8, backgroundColor: c.ink, alignItems: "center", justifyContent: "center", accessibilityNavigation: "ignored" }, () => {
                            __v("label", { value: "O", font: systemSemiboldFont(15), color: c.canvas });
                        });
                        __v("label", { value: "OpenCraft", font: systemSemiboldFont(15), color: c.ink });
                    });
                    __v("view", { flexDirection: "row", alignItems: "center", gap: 6 }, () => {
                        __v("label", { value: "\u6DF1\u8272", font: type.detail, color: c.muted });
                        __v(Toggle, { id: "toggle-dark-mode", label: "\u6DF1\u8272\u6A21\u5F0F", value: dark, dark: dark, onChange: nextDark => this.patchLab({ dark: nextDark }) });
                    });
                });
                isCatalogRoot && __v("view", { gap: 4 }, () => {
                    __v("label", { value: "Style Lab", color: c.ink, font: type.display, accessibilityCategory: "header" });
                    __v("label", { value: "iOS 27 Liquid Glass \u7EC4\u4EF6\u4E0E\u89C4\u8303", color: c.muted, font: type.detail });
                });
                state.view === 'example' ? this.examplePage()
                    : state.view === 'model' ? this.modelPreviewPage()
                        : state.detailPage ? __v("view", { gap: 20 }, () => {
                            this.renderDetailTitle();
                            this.renderActivePlayground();
                        }) : this.catalogList(false);
            });
        });
        {
            subpage && this.exampleToolbar(false);
        }
        {
            subpage && !modalOpen && __v("view", { position: "absolute", top: safeTop + 56, bottom: 0, left: 0, width: 28, zIndex: 5, accessibilityNavigation: "ignored", onDrag: event => {
                    const dx = Math.max(0, event.deltaX);
                    if (event.state === 2) {
                        if (dx > 88 || event.velocityX > 420) {
                            triggerHaptic('light');
                            this.popSubpage();
                        }
                        else {
                            this.animate(motion.springNav, () => {
                                this.setState({ swipeBackX: 0 });
                            });
                        }
                        return;
                    }
                    this.setState({ swipeBackX: dx });
                } });
        }
        {
            !subpage && keyboardHeight <= 0 && __v("view", { accessibilityId: "gallery-tabbar-wrap", position: "absolute", bottom: Math.max(14, safeBottom - 10), left: 0, right: 0, zIndex: 4, alignItems: "center", accessibilityNavigation: modalOpen ? 'ignored' : 'auto' }, () => {
                __v("view", { width: "100%", maxWidth: 340, paddingLeft: 16, paddingRight: 16 }, () => {
                    __v(TabBar, { id: "gallery-tabbar", label: "\u5E95\u90E8\u6807\u7B7E\u680F", items: tabItems, value: state.view, dark: dark, onChange: view => this.navigateWithTransition(view === 'example' ? { view, setting: 'workspace', detailPage: undefined } : { view, detailPage: undefined }, 'tab') });
                });
            });
        }
    }
    renderSplit() {
        const state = this.state;
        const safeTop = this.viewModel.safeAreaTop ?? 0;
        const safeBottom = this.viewModel.safeAreaBottom ?? 0;
        const keyboardHeight = this.viewModel.keyboardHeight ?? 0;
        const c = this.c;
        const dark = state.lab.dark;
        const theme = this.theme;
        const inNotifications = state.view === 'example' && state.setting === 'notifications';
        const modalOpen = state.confirming || state.sheetOpen || !!state.deletingModel;
        __v("view", { width: "100%", height: "100%", flexDirection: "row", paddingLeft: 14, paddingRight: 14, gap: 16 }, () => {
            // macOS 26 Tahoe Floating Liquid Glass Sidebar (inset 14pt top/bottom)
            __v(GlassPanel, { variant: "sidebar", dark, width: 292, marginTop: 14, marginBottom: 14, alignSelf: "stretch", borderRadius: radii.sidebar, slowClipping: true, accessibilityId: "style-lab-sidebar" }, () => {
                __v("scroll", { flexGrow: 1, flexBasis: 0, minHeight: 0, borderRadius: radii.sidebar }, () => {
                    __v("view", { paddingLeft: 12, paddingRight: 12, paddingTop: safeTop + 16, paddingBottom: Math.max(safeBottom + 24, keyboardHeight + 20), gap: 14 }, () => {
                        __v("view", { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingLeft: 4, paddingRight: 4 }, () => {
                            __v("view", { flexDirection: "row", alignItems: "center", gap: 9 }, () => {
                                __v(IconBadge, { icon: "sparkle", tone: "brand", size: 28, glow: true, dark });
                                __v("label", { value: "Style Lab", font: type.title, color: c.ink });
                            });
                            __v(Toggle, { id: "toggle-dark-mode", label: "\u6DF1\u8272\u6A21\u5F0F", value: dark, dark: dark, onChange: nextDark => this.patchLab({ theme: nextDark ? 'aurora' : 'mist' }) });
                        });
                        __v(SegmentedControl, {
                            id: "tahoe-theme-switch",
                            label: "\u89C6\u89C9\u4E3B\u9898",
                            value: theme,
                            dark,
                            options: [
                                { id: 'aurora', title: '\u6781\u5149' },
                                { id: 'mist', title: '\u6668\u96FE' },
                                { id: 'midnight', title: '\u6697\u9ED1' },
                            ],
                            onChange: nextTheme => this.patchLab({ theme: nextTheme }),
                        });
                        this.catalogList(true);
                    });
                });
            });
            __v("view", { flexGrow: 1, flexBasis: 0, minWidth: 0, height: "100%" }, () => {
                __v("scroll", { key: state.view === 'example' ? state.setting : (state.view === 'model' ? 'model' : state.lab.page), accessibilityId: "style-lab-content", flexGrow: 1, flexBasis: 0, minHeight: 0, scrollEnabled: !modalOpen, touchEnabled: !modalOpen, accessibilityNavigation: modalOpen ? 'ignored' : 'auto' }, () => {
                    __v("view", { width: "100%", maxWidth: 680, alignSelf: "center", paddingLeft: 14, paddingRight: 18, paddingTop: inNotifications ? safeTop + 72 : safeTop + 28, paddingBottom: Math.max(safeBottom + 54, keyboardHeight + 24), gap: 22 }, () => {
                        state.view === 'example' ? this.examplePage()
                            : state.view === 'model' ? this.modelPreviewPage()
                                : __v("view", { gap: 20 }, () => {
                                    this.renderDetailTitle();
                                    this.renderActivePlayground();
                                });
                    });
                });
                __v(VariableBlur, { position: "absolute", top: 0, left: 0, right: 0, height: 40, direction: "top", maxBlurLod: 1.65, zIndex: 3 });
                __v(VariableBlur, { position: "absolute", bottom: 0, left: 0, right: 0, height: 42, direction: "bottom", maxBlurLod: 1.75, zIndex: 3 });
                inNotifications && this.exampleToolbar(true);
            });
        });
    }
    onRender() {
        const state = this.state;
        const dark = state.lab.dark;
        const theme = this.theme;
        setActiveMaterial(state.lab.material || 'liquid');
        const wide = state.viewportWidth >= 768;
        __v("view", { width: "100%", height: "100%", onLayout: frame => {
                if (frame.width > 0 && Math.abs(frame.width - state.viewportWidth) >= 1) {
                    this.setState({ viewportWidth: frame.width });
                }
            } }, () => {
            __v(MeshBackdrop, { preset: theme, ribbons: true });
            wide ? this.renderSplit() : this.renderCompact();
            state.confirming && __v(ConfirmDialog, { id: "remove-dialog", title: state.view === 'example' ? '移除原型草稿？' : '确认操作？', message: state.view === 'example' ? '项目会从当前示例工作区移除。' : (state.lab.overlayMessage ? '这是 Style Lab 确认弹层预览。' : '确定继续吗？'), cancelTitle: "\u53D6\u6D88", confirmTitle: state.view === 'example' ? '移除项目' : '确认', destructive: state.view === 'example' ? true : state.lab.overlayDestructive, dark: dark, onCancel: () => this.setState({ confirming: false }), onConfirm: () => this.setState(state.view === 'example' ? { confirming: false, removed: true } : { confirming: false }) });
            state.deletingModel && __v(ConfirmDialog, { id: "preview-delete-dialog", title: "\u5220\u9664\u6A21\u578B\uFF1F", message: `${state.deletingModel}\nMock 示例操作，不会修改真实配置。`, cancelTitle: "\u53D6\u6D88", confirmTitle: "\u786E\u8BA4\u5220\u9664", destructive: true, dark: dark, onCancel: () => this.setState({ deletingModel: undefined }), onConfirm: () => this.setState({ deletingModel: undefined, modelTested: 'success' }) });
            state.sheetOpen && __v(ActionSheet, { id: "gallery-sheet", title: "\u539F\u578B\u8349\u7A3F\u64CD\u4F5C", message: state.lab.overlayMessage ? '选择要对当前组件样例执行的操作。' : undefined, dark: dark, actions: [
                    { id: 'duplicate', title: '复制一份', onPress: () => this.setState({ sheetOpen: false }) },
                    { id: 'export', title: '导出 JSON', onPress: () => this.setState({ sheetOpen: false }) },
                    { id: 'delete', title: '移除草稿', destructive: state.lab.overlayDestructive, onPress: () => this.setState({ sheetOpen: false }) },
                ], onCancel: () => this.setState({ sheetOpen: false }) });
        });
    }
}
