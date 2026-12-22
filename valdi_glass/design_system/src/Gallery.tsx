import { StatefulComponent } from 'valdi_core/src/Component';
import { systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { ActionSheet } from './ActionSheet';
import { Banner } from './Banner';
import { Button } from './Button';
import { ConfirmDialog } from './ConfirmDialog';
import { EmptyState } from './EmptyState';
import { Icon } from './Icon';
import { LabPlayground, LabState } from './LabPlaygrounds';
import { SegmentedControl } from './SegmentedControl';
import { SettingsGroup, SettingsRow } from './SettingsGroup';
import { catalogSections, LabPageId } from './StyleLabData';
import { TabBar } from './TabBar';
import { TextField } from './TextField';
import { Toggle } from './Toggle';
import { ColorTokens, radii, themeColors, type } from './tokens';
import { registerHapticHandler, triggerHaptic } from './haptics';

type GalleryProps = {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardHeight?: number;
  onHaptic?: (style: string) => void;
  onThemeChange?: (dark: boolean) => void;
};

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

type Activity = { title: string; detail: string };

const segmentContent: Record<string, { title: string; detail: string; items: readonly Activity[] }> = {
  overview: { title: '工作区概览', detail: '最近修改的项目和当前成员。',
    items: [{ title: '项目更新', detail: '2 条未读' }, { title: '成员动态', detail: '已读' }] },
  activity: { title: '最近活动', detail: '查看项目更新与成员操作。',
    items: [{ title: '原型草稿已更新', detail: '今天' }, { title: '新增一位成员', detail: '昨天' }] },
  archive: { title: '归档项目', detail: '从归档中查看以前的项目。',
    items: [{ title: '工作区搭建', detail: '已归档' }] },
};

const tabItems = [
  { id: 'controls', title: '目录', icon: 'home' as const },
  { id: 'example', title: '示例', icon: 'inbox' as const, badge: '2' },
  { id: 'model', title: '模型', icon: 'gear' as const },
];

type State = {
  viewportWidth: number;
  view: string;
  detailPage?: LabPageId;
  setting: string;
  segment: string;
  name: string;
  savedName: string;
  error?: string;
  saved: boolean;
  confirming: boolean;
  removed: boolean;
  sheetOpen: boolean;
  modelCategory: string;
  modelPrimary: string;
  modelApiKey: string;
  revealApiKey: boolean;
  modelTested?: 'success' | 'error';
  deletingModel?: string;
  searchQuery: string;
  pressingCatalogId?: LabPageId;
  pageEntered: boolean;
  navDirection: 'forward' | 'back' | 'tab';
  swipeBackX: number;
  lab: LabState;
};

export class Gallery extends StatefulComponent<GalleryProps, State> {
  onCreate(): void {
    registerHapticHandler(this.viewModel.onHaptic);
  }

  onViewModelUpdate(): void {
    registerHapticHandler(this.viewModel.onHaptic);
  }
  state: State = {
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
      page: 'foundation',
      dark: false,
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

  private get c(): ColorTokens {
    return themeColors(this.state.lab.dark);
  }

  private patchLab(patch: Partial<LabState>): void {
    if (patch.dark !== undefined) {
      this.viewModel.onThemeChange?.(patch.dark);
    }
    this.setState({ lab: { ...this.state.lab, ...patch } });
  }

  private saveName() {
    const name = this.state.name.trim();
    const length = Array.from(name).length;
    if (length < 2 || length > 30) {
      this.setState({ error: '工作区名称需为 2–30 个字符。', saved: false });
      return;
    }
    this.setState({ savedName: name, error: undefined, saved: true });
  }

  private navigateWithTransition(patch: Partial<State>, direction: 'forward' | 'back' | 'tab'): void {
    this.setState({ ...patch, pageEntered: false, navDirection: direction, swipeBackX: 0 });
    setTimeout(() => {
      if (this.isDestroyed()) return;
      this.animate({ stiffness: 360, damping: 32 }, () => {
        this.setState({ pageEntered: true });
      });
    }, 16);
  }

  private popSubpage(): void {
    const inNotifications = this.state.view === 'example' && this.state.setting === 'notifications';
    if (inNotifications) { this.navigateWithTransition({ setting: 'workspace' }, 'back'); return; }
    if (this.state.detailPage) { this.navigateWithTransition({ detailPage: undefined }, 'back'); return; }
    this.navigateWithTransition({ view: 'controls' }, 'back');
  }

  private openCatalogItem(id: LabPageId, wide: boolean): void {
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

  private catalogList(wide: boolean): void {
    const activeId: LabPageId = this.state.view === 'example' ? 'example'
      : this.state.view === 'model' ? 'model' : this.state.lab.page;
    const dark = this.state.lab.dark;
    const c = this.c;
    const query = this.state.searchQuery.trim().toLowerCase();
    const filtered = catalogSections
      .map(section => ({
        ...section,
        items: query
          ? section.items.filter(item =>
              item.title.toLowerCase().includes(query)
              || item.subtitle.toLowerCase().includes(query)
              || item.id.toLowerCase().includes(query))
          : section.items,
      }))
      .filter(section => section.items.length > 0);
    <TextField id="catalog-search" label="搜索组件或规范" hideLabel={true} clearTitle="清除"
      placeholder="搜索组件，如 glass / slider / modal"
      value={this.state.searchQuery} dark={dark}
      onChange={searchQuery => this.setState({ searchQuery })} />;
    {filtered.length === 0 && <EmptyState id="catalog-empty" icon="sparkle" title="未找到匹配组件"
      description="试试搜索 Button、Glass、TabBar 或 清空搜索词。"
      actionTitle="清空搜索" dark={dark} onAction={() => this.setState({ searchQuery: '' })} />}
    {filtered.forEach(section => {
      <SettingsGroup key={section.title} title={section.title} dark={dark}>
        {section.items.forEach((item, index) => {
          const selected = wide && activeId === item.id;
          const pressing = this.state.pressingCatalogId === item.id;
          <view key={item.id}>
            {index > 0 && <view height={0.5} marginLeft={52} backgroundColor={c.border} />}
            <view accessibilityId={`catalog-${item.id}`} accessibilityLabel={item.title}
              accessibilityCategory="button" accessibilityStateSelected={selected}
              onTouchStart={() => this.setState({ pressingCatalogId: item.id })}
              onTouchEnd={() => this.setState({ pressingCatalogId: undefined })}
              onTap={() => { this.setState({ pressingCatalogId: undefined }); this.openCatalogItem(item.id, wide); }}
              minHeight={54} paddingLeft={14} paddingRight={14} paddingTop={8} paddingBottom={8}
              flexDirection="row" alignItems="center" gap={12}
              backgroundColor={selected ? c.trackSoft : pressing ? c.trackSubtle : undefined}>
              <view width={30} height={30} borderRadius={8} backgroundColor={selected ? c.accent : c.trackSoft}
                alignItems="center" justifyContent="center" accessibilityNavigation="ignored">
                <Icon name={item.icon} size={17} color={selected ? '#FFFFFF' : c.accent} />
              </view>
              <view flexGrow={1} flexShrink={1} minWidth={0} gap={2}>
                <label value={item.title} font={type.body} color={c.ink} numberOfLines={1} />
                <label value={item.subtitle} font={type.detail} color={c.muted} numberOfLines={1} />
              </view>
              {!wide && <Icon name="chevronRight" size={15} color={c.disabled} />}
            </view>
          </view>;
        })}
      </SettingsGroup>;
    })}
  }

  private groupedList(title: string): void {
    const { setting } = this.state;
    const dark = this.state.lab.dark;
    <SettingsGroup title={title} dark={dark}>
      <SettingsRow id="setting-workspace" title="工作区" detail={this.state.savedName} selected={setting === 'workspace'}
        dark={dark} onSelect={() => this.setState({ setting: 'workspace' })} />
      <SettingsRow id="setting-notifications" title="通知" detail="活动与成员" selected={setting === 'notifications'} divider={true}
        dark={dark} onSelect={() => this.navigateWithTransition({ setting: 'notifications' }, 'forward')} />
      <SettingsRow id="setting-advanced" title="高级设置" detail="无管理权限" disabled={true} divider={true}
        dark={dark} onSelect={() => {}} />
    </SettingsGroup>;
  }

  private segmentDemo(title: string): void {
    const c = this.c;
    const dark = this.state.lab.dark;
    const content = segmentContent[this.state.segment];
    <view gap={7}>
      <label value={title} color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
      <SegmentedControl id="activity-view" label={title} value={this.state.segment} options={segments}
        dark={dark} onChange={segment => this.setState({ segment })} />
    </view>;
    <view accessibilityStateLiveRegion={true}>
      <SettingsGroup title={content.title} dark={dark}>
        {content.items.forEach((item, index) => {
          <view key={item.title}>
            {index > 0 && <view height={0.5} marginLeft={16} backgroundColor={c.border} />}
            <view flexDirection="row" minHeight={52} paddingLeft={16} paddingRight={16} alignItems="center" gap={8}>
              <label value={item.title} font={type.body} color={c.ink} flexGrow={1} flexShrink={1} />
              <label value={item.detail} font={type.body} color={c.muted} />
            </view>
          </view>;
        })}
      </SettingsGroup>
    </view>;
  }

  private inputDemo(): void {
    const state = this.state;
    const c = this.c;
    const dark = state.lab.dark;
    <view gap={6}>
      <view flexDirection="row" justifyContent="space-between" alignItems="center" paddingLeft={16} paddingRight={16}>
        <label value="工作区名称" color={c.ink} font={type.section} accessibilityCategory="header" />
        <view accessibilityId="save-name" accessibilityCategory="button" accessibilityLabel="保存名称" minHeight={44}
          justifyContent="center" paddingLeft={12} onTap={() => this.saveName()}>
          <label value="保存" color={c.accent} font={type.body} />
        </view>
      </view>
      <TextField id="workspace-name" label="工作区名称" value={state.name} error={state.error}
        hideLabel={true} dark={dark}
        placeholder="输入名称" hint="2–30 个字符，保存后会更新设置行。" clearTitle="清除工作区名称"
        onChange={name => this.setState({ name, error: undefined, saved: false })} onSubmit={() => this.saveName()} />
      {state.saved && <label value="已保存" marginLeft={16} color={c.accent} font={type.detail}
        accessibilityStateLiveRegion={true} />}
    </view>;
  }

  private removalDemo(title: string): void {
    const { removed } = this.state;
    const dark = this.state.lab.dark;
    const c = this.c;
    const id = removed ? 'restore-project' : 'remove-project';
    const onPress = () => removed ? this.setState({ removed: false }) : this.setState({ confirming: true });
    <SettingsGroup title={title} dark={dark}>
      <view accessibilityId={id} accessibilityCategory="button" accessibilityLabel={removed ? '恢复样例' : '移除项目'}
        onTap={onPress} minHeight={52} alignItems="center" justifyContent="center" padding={12}>
        <label value={removed ? '恢复样例' : '移除原型草稿'} color={removed ? c.accent : c.danger} font={type.body} />
      </view>
    </SettingsGroup>;
  }

  private examplePage(): void {
    const c = this.c;
    if (this.state.setting === 'workspace') {
      <label value="工作区设置" color={c.ink} font={type.display} accessibilityCategory="header" />;
      this.inputDemo();
      this.groupedList('偏好设置');
      this.removalDemo('项目');
    } else {
      <label value="通知" color={c.ink} font={type.display} accessibilityCategory="header" />;
      this.segmentDemo('通知视图');
    }
  }

  private modelPreviewPage(): void {
    const state = this.state;
    const dark = state.lab.dark;
    const c = this.c;
    const catalogByCategory: Record<string, ReadonlyArray<{ title: string; provider: string }>> = {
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
    <label value="模型配置" color={c.ink} font={type.display} accessibilityCategory="header" />;
    <view padding={18} gap={5} borderRadius={radii.group} backgroundColor={dark ? 'rgba(76, 126, 255, 0.20)' : '#EBF0FC'}>
      <label value="当前默认模型" color={c.accent} font={systemSemiboldFont(13)} accessibilityCategory="header" />
      <label value={state.modelPrimary} color={c.ink} font={systemSemiboldFont(24)} numberOfLines={0} />
      <label value={`${activeProvider} · Mock 预览数据`} color={c.muted} font={type.detail} />
    </view>;
    <SegmentedControl id="preview-model-category" label="模型分类" value={state.modelCategory}
      options={modelCategories} dark={dark}
      onChange={modelCategory => {
        const list = catalogByCategory[modelCategory] ?? catalogByCategory.coding_plan;
        this.setState({ modelCategory, modelPrimary: list[0].title, modelTested: undefined });
      }} />;
    <SettingsGroup title="已配置模型" dark={dark}>
      {models.map((item, index) => (
        <SettingsRow key={item.title} id={`preview-model-${index}`} title={item.title}
          detail={state.modelPrimary === item.title ? '主模型' : undefined}
          selected={state.modelPrimary === item.title} divider={index > 0} dark={dark}
          onSelect={() => this.setState({ modelPrimary: item.title })} />
      ))}
    </SettingsGroup>;
    <SettingsGroup title="凭据与检测" dark={dark}>
      <TextField id="preview-model-key" label="API Key" value={state.modelApiKey} placeholder="sk-..."
        hideLabel={true} inline={true} dark={dark}
        contentType={state.revealApiKey ? 'passwordVisible' : 'password'} autocapitalization="none"
        rightActionTitle={state.revealApiKey ? '隐藏' : '显示'}
        rightActionDisabled={!state.modelApiKey}
        onRightAction={() => this.setState({ revealApiKey: !state.revealApiKey })}
        onChange={modelApiKey => this.setState({ modelApiKey, modelTested: undefined })} />
      <view height={0.5} marginLeft={16} backgroundColor={c.border} />
      <SettingsRow id="preview-model-test" title="检测模型状态" divider={false} dark={dark}
        onSelect={() => this.setState({ modelTested: state.modelApiKey.trim() ? 'success' : 'error' })} />
    </SettingsGroup>;
    {state.modelTested && <Banner id="preview-model-banner"
      tone={state.modelTested === 'success' ? 'success' : 'danger'}
      title={state.modelTested === 'success' ? '模型可用性检测通过' : '请先输入 API Key'}
      message={state.modelTested === 'success' ? `${state.modelPrimary} · 142 ms` : 'Mock 校验提示，输入任意字符即可通过。'}
      dark={dark} onDismiss={() => this.setState({ modelTested: undefined })} />}
    <Button id="preview-model-delete" title="删除当前模型" variant="danger" dark={dark}
      onPress={() => this.setState({ deletingModel: state.modelPrimary })} />;
  }

  private exampleToolbar(wide: boolean): void {
    const { setting, confirming, sheetOpen, view, detailPage } = this.state;
    const safeTop = this.viewModel.safeAreaTop ?? 0;
    const dark = this.state.lab.dark;
    const c = this.c;
    const inNotifications = view === 'example' && setting === 'notifications';
    const title = inNotifications ? '工作区设置' : 'Style Lab';
    const modalOpen = confirming || sheetOpen || !!this.state.deletingModel;
    <view class={dark ? 'oc-example-toolbar oc-dark' : 'oc-example-toolbar'} position="absolute" top={0} left={wide ? 296 : 0} right={0} zIndex={4}
      paddingTop={safeTop} alignItems="center"
      opacity={this.state.pageEntered ? 1 : 0} translationY={this.state.pageEntered ? 0 : -6}
      accessibilityId="example-toolbar" accessibilityNavigation={modalOpen ? 'ignored' : 'auto'}>
      <view width="100%" maxWidth={wide ? 680 : 468} height={56} paddingLeft={16} paddingRight={16}
        flexDirection="row" alignItems="center" justifyContent="space-between">
        <glass class="oc-example-back oc-pill-button" accessibilityId="example-back"
          accessibilityCategory="button" accessibilityLabel={`返回 ${title}`}
          minHeight={44} borderRadius={radii.pill} paddingLeft={12} paddingRight={13} gap={5}
          flexDirection="row" alignItems="center" glassStyle="regular"
          glassTintColor={dark ? 'rgba(28, 28, 32, 0.24)' : 'rgba(255, 255, 255, 0.18)'}
          onTap={() => this.popSubpage()}>
          <Icon name="chevronLeft" size={18} color={c.ink} />
          <label value={title} color={c.ink} font={type.button} />
        </glass>
        <label value="OpenCraft" color={c.muted} font={type.detail} />
      </view>
    </view>;
  }

  private renderDetailTitle(): void {
    const page = this.state.lab.page;
    const c = this.c;
    const item = catalogSections.flatMap(s => s.items).find(i => i.id === page);
    if (!item) return;
    <view gap={4}>
      <label value={item.title} color={c.ink} font={type.display} accessibilityCategory="header" />
      <label value={item.subtitle} color={c.muted} font={type.detail} />
    </view>;
  }

  private renderActivePlayground(): void {
    <LabPlayground state={this.state.lab} onPatch={patch => this.patchLab(patch)}
      onOpenDialog={() => this.setState({ confirming: true })}
      onOpenSheet={() => this.setState({ sheetOpen: true })} />;
  }

  private renderCompact(): void {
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
    <scroll key={state.view === 'example' ? state.setting : (state.detailPage ?? state.view)}
      accessibilityId="style-lab-content" flexGrow={1} flexBasis={0} minHeight={0}
      scrollEnabled={!modalOpen} touchEnabled={!modalOpen} accessibilityNavigation={modalOpen ? 'ignored' : 'auto'}>
      <view width="100%" maxWidth={468} alignSelf="center" paddingLeft={16} paddingRight={16}
        paddingTop={subpage ? safeTop + 68 : safeTop + 20}
        paddingBottom={Math.max(safeBottom + 104, keyboardHeight + 24)} gap={subpage ? 24 : 20}
        translationX={tx} translationY={ty} opacity={pageOpacity}>
        {!subpage && <view flexDirection="row" alignItems="center" justifyContent="space-between" gap={10}>
          <view flexDirection="row" alignItems="center" gap={9}>
            <view width={26} height={26} borderRadius={8} backgroundColor={c.ink} alignItems="center" justifyContent="center"
              accessibilityNavigation="ignored">
              <label value="O" font={systemSemiboldFont(15)} color={c.canvas} />
            </view>
            <label value="OpenCraft" font={systemSemiboldFont(15)} color={c.ink} />
          </view>
          <view flexDirection="row" alignItems="center" gap={6}>
            <label value="深色" font={type.detail} color={c.muted} />
            <Toggle id="toggle-dark-mode" label="深色模式" value={dark} dark={dark}
              onChange={nextDark => this.patchLab({ dark: nextDark })} />
          </view>
        </view>}
        {isCatalogRoot && <view gap={4}>
          <label value="Style Lab" color={c.ink} font={type.display} accessibilityCategory="header" />
          <label value="iOS 27 Liquid Glass 组件与规范" color={c.muted} font={type.detail} />
        </view>}
        {state.view === 'example' ? this.examplePage()
          : state.view === 'model' ? this.modelPreviewPage()
          : state.detailPage ? <view gap={20}>{this.renderDetailTitle()}{this.renderActivePlayground()}</view>
          : this.catalogList(false)}
      </view>
    </scroll>;
    {subpage && this.exampleToolbar(false)}
    {subpage && !modalOpen && <view position="absolute" top={safeTop + 56} bottom={0} left={0} width={28} zIndex={5}
      accessibilityNavigation="ignored"
      onDrag={event => {
        const dx = Math.max(0, event.deltaX);
        if (event.state === 2) {
          if (dx > 88 || event.velocityX > 420) {
            triggerHaptic('light');
            this.popSubpage();
          } else {
            this.animate({ stiffness: 360, damping: 32 }, () => {
              this.setState({ swipeBackX: 0 });
            });
          }
          return;
        }
        this.setState({ swipeBackX: dx });
      }} />}
    {!subpage && keyboardHeight <= 0 && <view accessibilityId="gallery-tabbar-wrap" position="absolute" bottom={Math.max(14, safeBottom - 10)} left={0} right={0} zIndex={4} alignItems="center"
      accessibilityNavigation={modalOpen ? 'ignored' : 'auto'}>
      <view width="100%" maxWidth={340} paddingLeft={16} paddingRight={16}>
        <TabBar id="gallery-tabbar" label="底部标签栏" items={tabItems} value={state.view} dark={dark}
          onChange={view => this.navigateWithTransition(
            view === 'example' ? { view, setting: 'workspace', detailPage: undefined } : { view, detailPage: undefined },
            'tab',
          )} />
      </view>
    </view>}
  }

  private renderSplit(): void {
    const state = this.state;
    const safeTop = this.viewModel.safeAreaTop ?? 0;
    const safeBottom = this.viewModel.safeAreaBottom ?? 0;
    const keyboardHeight = this.viewModel.keyboardHeight ?? 0;
    const c = this.c;
    const dark = state.lab.dark;
    const inNotifications = state.view === 'example' && state.setting === 'notifications';
    const modalOpen = state.confirming || state.sheetOpen || !!state.deletingModel;
    <view width="100%" height="100%" flexDirection="row">
      <view width={296} height="100%" backgroundColor={dark ? '#111113' : '#EAEAEF'}
        accessibilityId="style-lab-sidebar">
        <scroll flexGrow={1} flexBasis={0} minHeight={0}>
          <view paddingLeft={14} paddingRight={14} paddingTop={safeTop + 20} paddingBottom={Math.max(safeBottom + 28, keyboardHeight + 24)} gap={18}>
            <view flexDirection="row" alignItems="center" justifyContent="space-between">
              <view flexDirection="row" alignItems="center" gap={8}>
                <view width={26} height={26} borderRadius={8} backgroundColor={c.ink} alignItems="center" justifyContent="center"
                  accessibilityNavigation="ignored">
                  <label value="O" font={systemSemiboldFont(15)} color={c.canvas} />
                </view>
                <label value="Style Lab" font={systemSemiboldFont(18)} color={c.ink} />
              </view>
              <Toggle id="toggle-dark-mode" label="深色模式" value={dark} dark={dark}
                onChange={nextDark => this.patchLab({ dark: nextDark })} />
            </view>
            {this.catalogList(true)}
          </view>
        </scroll>
      </view>
      <view width={0.5} height="100%" backgroundColor={c.border} />
      <view flexGrow={1} flexBasis={0} minWidth={0} height="100%" backgroundColor={c.canvas}>
        <scroll key={state.view === 'example' ? state.setting : (state.view === 'model' ? 'model' : state.lab.page)}
          accessibilityId="style-lab-content" flexGrow={1} flexBasis={0} minHeight={0}
          scrollEnabled={!modalOpen} touchEnabled={!modalOpen} accessibilityNavigation={modalOpen ? 'ignored' : 'auto'}>
          <view width="100%" maxWidth={680} alignSelf="center" paddingLeft={28} paddingRight={28}
            paddingTop={inNotifications ? safeTop + 70 : safeTop + 26}
            paddingBottom={Math.max(safeBottom + 48, keyboardHeight + 24)} gap={22}>
            {state.view === 'example' ? this.examplePage()
              : state.view === 'model' ? this.modelPreviewPage()
              : <view gap={22}>{this.renderDetailTitle()}{this.renderActivePlayground()}</view>}
          </view>
        </scroll>
        {inNotifications && this.exampleToolbar(true)}
      </view>
    </view>;
  }

  onRender(): void {
    const state = this.state;
    const c = this.c;
    const dark = state.lab.dark;
    const wide = state.viewportWidth >= 768;
    <view width="100%" height="100%" backgroundColor={c.canvas}
      onLayout={frame => {
        if (frame.width > 0 && Math.abs(frame.width - state.viewportWidth) >= 1) {
          this.setState({ viewportWidth: frame.width });
        }
      }}>
      {wide ? this.renderSplit() : this.renderCompact()}
      {state.confirming && <ConfirmDialog id="remove-dialog"
        title={state.view === 'example' ? '移除原型草稿？' : '确认操作？'}
        message={state.view === 'example' ? '项目会从当前示例工作区移除。' : (state.lab.overlayMessage ? '这是 Style Lab 确认弹层预览。' : '确定继续吗？')}
        cancelTitle="取消" confirmTitle={state.view === 'example' ? '移除项目' : '确认'}
        destructive={state.view === 'example' ? true : state.lab.overlayDestructive} dark={dark}
        onCancel={() => this.setState({ confirming: false })}
        onConfirm={() => this.setState(state.view === 'example' ? { confirming: false, removed: true } : { confirming: false })} />}
      {state.deletingModel && <ConfirmDialog id="preview-delete-dialog" title="删除模型？"
        message={`${state.deletingModel}\nMock 示例操作，不会修改真实配置。`} cancelTitle="取消" confirmTitle="确认删除"
        destructive={true} dark={dark}
        onCancel={() => this.setState({ deletingModel: undefined })}
        onConfirm={() => this.setState({ deletingModel: undefined, modelTested: 'success' })} />}
      {state.sheetOpen && <ActionSheet id="gallery-sheet" title="原型草稿操作"
        message={state.lab.overlayMessage ? '选择要对当前组件样例执行的操作。' : undefined} dark={dark}
        actions={[
          { id: 'duplicate', title: '复制一份', onPress: () => this.setState({ sheetOpen: false }) },
          { id: 'export', title: '导出 JSON', onPress: () => this.setState({ sheetOpen: false }) },
          { id: 'delete', title: '移除草稿', destructive: state.lab.overlayDestructive, onPress: () => this.setState({ sheetOpen: false }) },
        ]}
        onCancel={() => this.setState({ sheetOpen: false })} />}
    </view>;
  }
}
