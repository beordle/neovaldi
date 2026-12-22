import { Component } from 'valdi_core/src/Component';
import { systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { Banner } from './Banner';
import { BentoCard } from './BentoCard';
import { Button } from './Button';
import { CapsuleCarousel } from './CapsuleCarousel';
import { EmptyState } from './EmptyState';
import { PageControl } from './PageControl';
import { ProgressBar } from './ProgressBar';
import { SegmentedControl } from './SegmentedControl';
import { SettingsGroup, SettingsRow } from './SettingsGroup';
import { Slider } from './Slider';
import { Stepper } from './Stepper';
import { colorSwatches, LabPageId } from './StyleLabData';
import { TabBar } from './TabBar';
import { TextField } from './TextField';
import { ThumbnailStrip } from './ThumbnailStrip';
import { Toggle } from './Toggle';
import { ColorTokens, radii, themeColors, type } from './tokens';

export type LabState = {
  page: LabPageId;
  dark: boolean;
  // Button lab
  btnVariant: 'primary' | 'quiet' | 'danger';
  btnDisabled: boolean;
  btnLongText: boolean;
  btnClicks: number;
  // Toggle & Stepper lab
  toggleVal: boolean;
  toggleDisabled: boolean;
  stepperVal: number;
  stepperStep: number;
  // Slider lab
  sliderVal: number;
  sliderGlyphs: boolean;
  sliderDisabled: boolean;
  sliderStep: number;
  // Segmented lab
  segmentCount: number;
  segmentVal: string;
  segmentDisabled: boolean;
  // TextField lab
  tfMode: 'default' | 'password' | 'url';
  tfValue: string;
  tfError: boolean;
  tfDisabled: boolean;
  tfReveal: boolean;
  // TabBar lab
  tabCount: number;
  tabBadge: boolean;
  tabVal: string;
  // PageControl lab
  pageCount: number;
  pageCurrent: number;
  pageBg: boolean;
  // SettingsGroup lab
  rowSelected: string;
  rowDetail: boolean;
  // Banner lab
  bannerTone: 'info' | 'success' | 'warning' | 'danger';
  bannerAction: boolean;
  bannerDismiss: boolean;
  bannerShown: boolean;
  // Overlays lab
  overlayDestructive: boolean;
  overlayMessage: boolean;
  // EmptyState lab
  emptyAction: boolean;
  // Explore Bento & Carousel lab
  bentoSlide: number;
  bentoStatus: boolean;
  bentoExpanded: boolean;
};

type Props = {
  state: LabState;
  onPatch(patch: Partial<LabState>): void;
  onOpenDialog(): void;
  onOpenSheet(): void;
};

/** Renders the Stage + Inspector playground for a selected Style Lab component. */
export class LabPlayground extends Component<Props> {
  private get c(): ColorTokens {
    return themeColors(this.viewModel.state.dark);
  }

  private stage(title: string, renderContent: () => void): void {
    const c = this.c;
    <view gap={7}>
      <label value={title} color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
      <view padding={20} borderRadius={radii.group} backgroundColor={c.surface}
        borderWidth={0.5} borderColor={c.border} alignItems="center" justifyContent="center" gap={12}>
        {renderContent()}
      </view>
    </view>;
  }

  private inspectorRow(label: string, right: () => void, divider = false): void {
    const c = this.c;
    <view>
      {divider && <view height={0.5} marginLeft={16} backgroundColor={c.border} />}
      <view minHeight={52} paddingLeft={16} paddingRight={16} paddingTop={6} paddingBottom={6}
        flexDirection="row" alignItems="center" gap={8}>
        <label value={label} font={type.body} color={c.ink} flexGrow={1} flexShrink={1} />
        {right()}
      </view>
    </view>;
  }

  onRender(): void {
    const { state, onPatch, onOpenDialog, onOpenSheet } = this.viewModel;
    const c = this.c;
    const dark = state.dark;

    if (state.page === 'foundation') {
      const swatches = colorSwatches(c);
      <view gap={20}>
        <SettingsGroup title="语义色板（Color Tokens）" dark={dark}>
          {swatches.map((s, i) => (
            <view key={s.name}>
              {i > 0 && <view height={0.5} marginLeft={16} backgroundColor={c.border} />}
              <view minHeight={50} paddingLeft={16} paddingRight={16} flexDirection="row" alignItems="center" gap={12}>
                <view width={28} height={28} borderRadius={8} backgroundColor={s.value}
                  borderWidth={0.5} borderColor={c.border} />
                <label value={s.name} font={type.body} color={c.ink} flexGrow={1} />
                <label value={s.value} font={type.detail} color={c.muted} />
              </view>
            </view>
          ))}
        </SettingsGroup>
        <view gap={7}>
          <label value="Liquid Glass 穿透测试" color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
          <view height={128} borderRadius={radii.group} backgroundColor={c.accent} padding={16}
            justifyContent="center" alignItems="center" slowClipping={true}>
            <view position="absolute" top={-18} left={-12} width={110} height={110} borderRadius={55}
              backgroundColor={c.success} opacity={0.85} />
            <view position="absolute" bottom={-24} right={-10} width={120} height={120} borderRadius={60}
              backgroundColor={c.danger} opacity={0.75} />
            <glass width="100%" height={76} borderRadius={26} glassStyle="regular"
              glassTintColor={dark ? 'rgba(28, 28, 32, 0.24)' : 'rgba(255, 255, 255, 0.18)'}
              borderWidth={0.5} borderColor={dark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(255, 255, 255, 0.45)'}
              justifyContent="center" alignItems="center">
              <label value="iOS 27 Liquid Glass Surface" font={type.section} color={c.ink} />
            </glass>
          </view>
        </view>
        <SettingsGroup title="字阶规范（Typography）" dark={dark}>
          <view padding={16} gap={8}>
            <label value="Display · 34pt Semibold" font={type.display} color={c.ink} />
            <label value="Section · 17pt Semibold" font={type.section} color={c.ink} />
            <label value="Body · 17pt Regular" font={type.body} color={c.ink} />
            <label value="Button · 16pt Semibold" font={type.button} color={c.accent} />
            <label value="Detail · 13pt Regular" font={type.detail} color={c.muted} />
          </view>
        </SettingsGroup>
      </view>;
      return;
    }

    if (state.page === 'button') {
      this.stage('PREVIEW STAGE', () => {
        <Button id="lab-btn-preview"
          title={state.btnLongText ? '保存并应用到当前工作区设置' : `操作按钮（已点 ${state.btnClicks} 次）`}
          variant={state.btnVariant} disabled={state.btnDisabled} dark={dark}
          onPress={() => onPatch({ btnClicks: state.btnClicks + 1 })} />;
      });
      <view gap={7}>
        <label value="INSPECTOR 参数调节" color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
        <SegmentedControl id="lab-btn-variant" label="按钮变体" value={state.btnVariant} dark={dark}
          options={[{ id: 'primary', title: 'Primary' }, { id: 'quiet', title: 'Quiet' }, { id: 'danger', title: 'Danger' }]}
          onChange={v => onPatch({ btnVariant: v as LabState['btnVariant'] })} />
      </view>;
      <SettingsGroup title="状态开关" dark={dark}>
        {this.inspectorRow('禁用态（disabled）', () => (
          <Toggle id="lab-btn-disabled" label="禁用态" value={state.btnDisabled} dark={dark}
            onChange={btnDisabled => onPatch({ btnDisabled })} />
        ))}
        {this.inspectorRow('多行长文案', () => (
          <Toggle id="lab-btn-long" label="多行长文案" value={state.btnLongText} dark={dark}
            onChange={btnLongText => onPatch({ btnLongText })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'toggle-stepper') {
      this.stage('PREVIEW STAGE', () => {
        <view width="100%" flexDirection="row" justifyContent="space-around" alignItems="center">
          <Toggle id="toggle-auto-sync" label="示例开关" value={state.toggleVal} disabled={state.toggleDisabled}
            dark={dark} onChange={toggleVal => onPatch({ toggleVal })} />
          <Stepper id="stepper-retry" label="示例步进器" value={state.stepperVal} min={0} max={10}
            step={state.stepperStep} disabled={state.toggleDisabled} dark={dark}
            onChange={stepperVal => onPatch({ stepperVal })} />
        </view>;
        <label value={`开关：${state.toggleVal ? '开' : '关'} · 数值：${state.stepperVal}`} font={type.detail} color={c.muted} />
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('禁用态（disabled）', () => (
          <Toggle id="lab-ts-disabled" label="禁用态" value={state.toggleDisabled} dark={dark}
            onChange={toggleDisabled => onPatch({ toggleDisabled })} />
        ))}
        {this.inspectorRow('步进器步长（step）', () => (
          <Stepper id="lab-ts-step" label="步长" value={state.stepperStep} min={1} max={5} dark={dark}
            onChange={stepperStep => onPatch({ stepperStep })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'slider') {
      this.stage('PREVIEW STAGE', () => {
        <view width="100%" gap={14}>
          <Slider id="slider-quality" label="亮度调节" value={state.sliderVal} min={0} max={100}
            step={state.sliderStep} disabled={state.sliderDisabled} dark={dark}
            minIcon={state.sliderGlyphs ? 'sunDim' : undefined}
            maxIcon={state.sliderGlyphs ? 'sunMax' : undefined}
            onChange={sliderVal => onPatch({ sliderVal })} />
          <ProgressBar id="progress-sync" label="联动进度条" progress={state.sliderVal / 100}
            detail={`${state.sliderVal}%`} dark={dark} />
        </view>;
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('显示端点图标（Glyphs）', () => (
          <Toggle id="lab-slider-glyphs" label="端点图标" value={state.sliderGlyphs} dark={dark}
            onChange={sliderGlyphs => onPatch({ sliderGlyphs })} />
        ))}
        {this.inspectorRow('禁用态（disabled）', () => (
          <Toggle id="lab-slider-disabled" label="禁用态" value={state.sliderDisabled} dark={dark}
            onChange={sliderDisabled => onPatch({ sliderDisabled })} />
        ), true)}
        {this.inspectorRow(`步长：${state.sliderStep}`, () => (
          <Stepper id="lab-slider-step" label="步长" value={state.sliderStep} min={1} max={20} step={4} dark={dark}
            onChange={sliderStep => onPatch({ sliderStep })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'segmented') {
      const opts = state.segmentCount === 2
        ? [{ id: 'overview', title: '概览' }, { id: 'archive', title: '归档' }]
        : [{ id: 'overview', title: '概览' }, { id: 'activity', title: '活动' }, { id: 'archive', title: '归档' }];
      this.stage('PREVIEW STAGE', () => {
        <view width="100%" gap={10}>
          <SegmentedControl id="activity-view" label="分段实验" value={state.segmentVal} options={opts}
            disabled={state.segmentDisabled} dark={dark} onChange={segmentVal => onPatch({ segmentVal })} />
          <label value={`当前选中：${state.segmentVal}`} font={type.detail} color={c.muted} textAlign="center" />
        </view>;
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('分段数量（2 或 3）', () => (
          <Stepper id="lab-seg-count" label="分段数量" value={state.segmentCount} min={2} max={3} dark={dark}
            onChange={segmentCount => onPatch({ segmentCount, segmentVal: 'overview' })} />
        ))}
        {this.inspectorRow('禁用态（disabled）', () => (
          <Toggle id="lab-seg-disabled" label="禁用态" value={state.segmentDisabled} dark={dark}
            onChange={segmentDisabled => onPatch({ segmentDisabled })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'textfield') {
      this.stage('PREVIEW STAGE', () => {
        <view width="100%">
          <TextField id="lab-textfield-preview" label="输入样例" value={state.tfValue}
            placeholder={state.tfMode === 'url' ? 'https://api.example.com' : state.tfMode === 'password' ? 'sk-...' : '输入工作区名称'}
            error={state.tfError ? '格式校验未通过，请检查输入内容。' : undefined}
            hint="支持清除按钮、错误态和右侧明文切换。"
            clearTitle="清除输入" disabled={state.tfDisabled} dark={dark}
            contentType={state.tfMode === 'password' ? (state.tfReveal ? 'passwordVisible' : 'password') : state.tfMode === 'url' ? 'url' : 'noSuggestions'}
            rightActionTitle={state.tfMode === 'password' ? (state.tfReveal ? '隐藏' : '显示') : undefined}
            rightActionDisabled={!state.tfValue}
            onRightAction={() => onPatch({ tfReveal: !state.tfReveal })}
            onChange={tfValue => onPatch({ tfValue })} />
        </view>;
      });
      <view gap={7}>
        <label value="INSPECTOR 输入类型" color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
        <SegmentedControl id="lab-tf-mode" label="输入类型" value={state.tfMode} dark={dark}
          options={[{ id: 'default', title: '普通文本' }, { id: 'password', title: '密码' }, { id: 'url', title: 'URL' }]}
          onChange={v => onPatch({ tfMode: v as LabState['tfMode'] })} />
      </view>;
      <SettingsGroup title="状态开关" dark={dark}>
        {this.inspectorRow('显示错误提示', () => (
          <Toggle id="lab-tf-error" label="错误提示" value={state.tfError} dark={dark}
            onChange={tfError => onPatch({ tfError })} />
        ))}
        {this.inspectorRow('禁用态（disabled）', () => (
          <Toggle id="lab-tf-disabled" label="禁用态" value={state.tfDisabled} dark={dark}
            onChange={tfDisabled => onPatch({ tfDisabled })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'tabbar') {
      const items = [
        { id: 'home', title: '概览', icon: 'home' as const },
        { id: 'inbox', title: '通知', icon: 'inbox' as const, badge: state.tabBadge ? '2' : undefined },
        ...(state.tabCount >= 3 ? [{ id: 'gear', title: '设置', icon: 'gear' as const }] : []),
        ...(state.tabCount >= 4 ? [{ id: 'more', title: '发现', icon: 'sparkle' as const }] : []),
      ];
      this.stage('PREVIEW STAGE', () => {
        <view width="100%" gap={10}>
          <TabBar id="lab-tabbar-preview" label="底部标签栏预览" items={items} value={state.tabVal} dark={dark}
            onChange={tabVal => onPatch({ tabVal })} />
          <label value={`当前激活 Tab：${state.tabVal}`} font={type.detail} color={c.muted} textAlign="center" />
        </view>;
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('Tab 数量（2–4）', () => (
          <Stepper id="lab-tab-count" label="Tab 数量" value={state.tabCount} min={2} max={4} dark={dark}
            onChange={tabCount => onPatch({ tabCount, tabVal: 'home' })} />
        ))}
        {this.inspectorRow('显示通知角标（Badge）', () => (
          <Toggle id="lab-tab-badge" label="角标" value={state.tabBadge} dark={dark}
            onChange={tabBadge => onPatch({ tabBadge })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'page-control') {
      this.stage('PREVIEW STAGE', () => {
        <PageControl id="gallery-pages" label="分页实验" count={state.pageCount} current={state.pageCurrent}
          showBackground={state.pageBg} dark={dark} onChange={pageCurrent => onPatch({ pageCurrent })} />;
        <label value={`第 ${state.pageCurrent + 1} / ${state.pageCount} 页`} font={type.detail} color={c.muted} />
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('总页数（2–7）', () => (
          <Stepper id="lab-pc-count" label="总页数" value={state.pageCount} min={2} max={7} dark={dark}
            onChange={pageCount => onPatch({ pageCount, pageCurrent: Math.min(state.pageCurrent, pageCount - 1) })} />
        ))}
        {this.inspectorRow('显示胶囊底色', () => (
          <Toggle id="lab-pc-bg" label="胶囊底色" value={state.pageBg} dark={dark}
            onChange={pageBg => onPatch({ pageBg })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'settings-group') {
      <SettingsGroup title="PREVIEW STAGE" dark={dark}>
        <SettingsRow id="lab-row-1" title="模型偏好" detail={state.rowDetail ? 'Claude 4.5' : undefined}
          selected={state.rowSelected === 'a'} dark={dark} onSelect={() => onPatch({ rowSelected: 'a' })} />
        <SettingsRow id="lab-row-2" title="通知提醒" detail={state.rowDetail ? '仅重要消息' : undefined}
          selected={state.rowSelected === 'b'} divider={true} dark={dark} onSelect={() => onPatch({ rowSelected: 'b' })} />
        <SettingsRow id="lab-row-3" title="只读锁定项" detail={state.rowDetail ? '无权限' : undefined}
          disabled={true} divider={true} dark={dark} onSelect={() => {}} />
      </SettingsGroup>;
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('显示右侧详情值', () => (
          <Toggle id="lab-row-detail" label="详情值" value={state.rowDetail} dark={dark}
            onChange={rowDetail => onPatch({ rowDetail })} />
        ))}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'banner') {
      this.stage('PREVIEW STAGE', () => {
        <view width="100%">
          {state.bannerShown ? <Banner id="gallery-banner" tone={state.bannerTone} title="状态横幅预览"
            message="可实时切换语义色调、操作按钮与关闭按钮。"
            actionTitle={state.bannerAction ? '查看' : undefined}
            onAction={state.bannerAction ? () => onOpenSheet() : undefined}
            onDismiss={state.bannerDismiss ? () => onPatch({ bannerShown: false }) : undefined}
            dark={dark} />
            : <Button id="restore-banner" title="恢复横幅" variant="quiet" dark={dark}
              onPress={() => onPatch({ bannerShown: true })} />}
        </view>;
      });
      <view gap={7}>
        <label value="INSPECTOR 语义色调" color={c.muted} font={type.detail} marginLeft={16} accessibilityCategory="header" />
        <SegmentedControl id="lab-banner-tone" label="色调" value={state.bannerTone} dark={dark}
          options={[
            { id: 'info', title: 'Info' },
            { id: 'success', title: 'Success' },
            { id: 'warning', title: 'Warn' },
            { id: 'danger', title: 'Danger' },
          ]}
          onChange={v => onPatch({ bannerTone: v as LabState['bannerTone'], bannerShown: true })} />
      </view>;
      <SettingsGroup title="按钮显隐" dark={dark}>
        {this.inspectorRow('显示操作按钮', () => (
          <Toggle id="lab-banner-action" label="操作按钮" value={state.bannerAction} dark={dark}
            onChange={bannerAction => onPatch({ bannerAction })} />
        ))}
        {this.inspectorRow('显示关闭按钮', () => (
          <Toggle id="lab-banner-dismiss" label="关闭按钮" value={state.bannerDismiss} dark={dark}
            onChange={bannerDismiss => onPatch({ bannerDismiss })} />
        ), true)}
      </SettingsGroup>;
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
        <view width="100%" gap={14}>
          <CapsuleCarousel id="lab-capsule-carousel" label="人设焦点轮播"
            slides={sampleSlides} currentIndex={state.bentoSlide} dark={dark}
            onIndexChange={bentoSlide => onPatch({ bentoSlide })}
            onAction={(_id, bentoSlide) => onPatch({ bentoSlide })} />
          <ThumbnailStrip id="lab-thumb-strip" label="人设缩略图栏"
            items={sampleThumbs} selectedIndex={state.bentoSlide} dark={dark}
            onSelect={bentoSlide => onPatch({ bentoSlide })} />
          <view width="100%" flexDirection="row" gap={10}>
            <view flexGrow={1} flexBasis={0}>
              <BentoCard id="lab-bento-channel" title="通道" glyph="channel"
                status={state.bentoStatus ? '微信 · 飞书' : undefined} dark={dark}
                onPress={() => {}} />
            </view>
            <view flexGrow={1} flexBasis={0}>
              <BentoCard id="lab-bento-manage" title="管理" glyph="manage"
                mutedTitle={true} expandable={true} expanded={state.bentoExpanded} dark={dark}
                onPress={() => onPatch({ bentoExpanded: !state.bentoExpanded })} />
            </view>
          </view>
        </view>;
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('显示卡片轻状态摘要', () => (
          <Toggle id="lab-bento-status" label="轻状态摘要" value={state.bentoStatus} dark={dark}
            onChange={bentoStatus => onPatch({ bentoStatus })} />
        ))}
        {this.inspectorRow('展开管理折叠状态', () => (
          <Toggle id="lab-bento-expanded" label="展开管理" value={state.bentoExpanded} dark={dark}
            onChange={bentoExpanded => onPatch({ bentoExpanded })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    if (state.page === 'overlays') {
      this.stage('PREVIEW STAGE', () => {
        <view width="100%" flexDirection="row" gap={10}>
          <view flexGrow={1} flexBasis={0}>
            <Button id="lab-open-sheet" title="弹出 ActionSheet" dark={dark} onPress={onOpenSheet} />
          </view>
          <view flexGrow={1} flexBasis={0}>
            <Button id="lab-open-dialog" title="弹出 ConfirmDialog" variant={state.overlayDestructive ? 'danger' : 'quiet'}
              dark={dark} onPress={onOpenDialog} />
          </view>
        </view>;
      });
      <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
        {this.inspectorRow('危险操作模式（destructive）', () => (
          <Toggle id="lab-overlay-destructive" label="危险操作" value={state.overlayDestructive} dark={dark}
            onChange={overlayDestructive => onPatch({ overlayDestructive })} />
        ))}
        {this.inspectorRow('显示副标题说明', () => (
          <Toggle id="lab-overlay-message" label="副标题" value={state.overlayMessage} dark={dark}
            onChange={overlayMessage => onPatch({ overlayMessage })} />
        ), true)}
      </SettingsGroup>;
      return;
    }

    this.stage('PREVIEW STAGE', () => {
      <view width="100%">
        <EmptyState id="gallery-empty" title="暂无自定义模板"
          description="创建或导入 Apple iOS 27 UI Kit 模板后，将显示在这里。"
          actionTitle={state.emptyAction ? '新建模板' : undefined}
          dark={dark} onAction={() => onPatch({ pageCurrent: 0 })} />
      </view>;
    });
    <SettingsGroup title="INSPECTOR 参数调节" dark={dark}>
      {this.inspectorRow('显示主操作按钮', () => (
        <Toggle id="lab-empty-action" label="主操作按钮" value={state.emptyAction} dark={dark}
          onChange={emptyAction => onPatch({ emptyAction })} />
      ))}
    </SettingsGroup>;
  }
}
