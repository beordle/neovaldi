import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { LiquidGlass, MeshGradient } from 'glass_kit/src/GlassSurface';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { GlassTextArea } from 'glass_kit/src/GlassTextArea';
import { darkGlassTheme, GlassTheme, lightGlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemFont, systemMediumFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import type { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';

/**
 * @ViewModel
 * @ExportModel
 */
export interface LightVelaGlassViewModel {
  rootJson?: string;
  safeAreaTop?: number;
  safeAreaRight?: number;
  safeAreaBottom?: number;
  safeAreaLeft?: number;
  keyboardInset?: number;
  editingFieldBottom?: number;
  onEvent?: (type: string, value: string) => void;
}

interface ParsedInboxEntry {
  kind?: string;
  key?: string;
  chatId?: string;
  id?: string;
  title?: string;
  subtitle?: string;
  preview?: string;
  timeText?: string;
  unread?: boolean;
  pinned?: boolean;
}

interface ParsedChatItem {
  id?: string;
  key?: string;
  kind?: string;
  appearance?: string;
  role?: string;
  text?: string;
  copyText?: string;
  markdown?: string;
  aiGeneratedLabel?: string;
  blocks?: Array<{ text?: string; markdown?: string; code?: string; value?: string }>;
}

interface ParsedSnapshot {
  authPhase?: string;
  isDark?: boolean;
  activeTab?: string;
  activeBotName?: string;
  activeChatId?: string | null;
  activeChatTitle?: string;
  aiGeneratedLabel?: string;
  isStreaming?: boolean;
  inboxLoading?: boolean;
  inboxEntries?: ParsedInboxEntry[];
  chatItems?: ParsedChatItem[];
  creativeItems?: Array<{ id?: string; title?: string; subtitle?: string; kind?: string }>;
  automations?: Array<{ id?: string; name?: string; schedule?: string; paused?: boolean }>;
  homeActivityGroups?: Array<{ id?: string; title?: string; rows?: Array<{ id?: string; title?: string; detail?: string }> }>;
}

interface ParsedRoot {
  chatPlaceholder?: string;
  snapshot?: ParsedSnapshot;
}

interface LightVelaState {
  inConversation: boolean;
  activeTab: string;
  draftText: string;
  localChatId: string | null;
  showJumpToLatest: boolean;
}

const TABS: Array<{ id: string; item: GlassTabBarItem }> = [
  { id: 'chat', item: { label: '对话', icon: 'mail' } },
  { id: 'home', item: { label: '首页', icon: 'sparkle' } },
  { id: 'creative', item: { label: '创作', icon: 'layers' } },
  { id: 'automation', item: { label: '任务', icon: 'bolt' } },
];

function extractMessageText(item: ParsedChatItem): string {
  if (typeof item.copyText === 'string' && item.copyText.trim().length > 0) return item.copyText.trim();
  if (typeof item.text === 'string' && item.text.trim().length > 0) return item.text.trim();
  if (typeof item.markdown === 'string' && item.markdown.trim().length > 0) return item.markdown.trim();
  if (Array.isArray(item.blocks)) {
    const parts: string[] = [];
    for (const b of item.blocks) {
      if (!b) continue;
      const t = b.text || b.markdown || b.code || b.value;
      if (typeof t === 'string' && t.trim().length > 0) parts.push(t.trim());
    }
    if (parts.length > 0) return parts.join('\n');
  }
  return '';
}

function parseRoot(raw?: string): ParsedRoot {
  if (!raw) return {};
  try {
    const obj = JSON.parse(raw);
    if (obj && typeof obj === 'object') {
      if (obj.snapshot && typeof obj.snapshot === 'object') {
        return obj as ParsedRoot;
      }
      return { snapshot: obj as ParsedSnapshot };
    }
  } catch {
    // Ignore malformed incremental updates.
  }
  return {};
}

/**
 * Unified single-framebuffer LightVela Workbench powered by NeoValdi (`valdi_glass` + `glass_kit`).
 *
 * Renders the Tahoe MeshGradient wallpaper, scrollable inbox / chat message stream, floating
 * LiquidGlass header, floating GlassTabBar, and multiline GlassTextArea composer inside ONE
 * GPU framebuffer so scrolling content refracts live through every glass control.
 *
 * @Component
 */
export class LightVelaGlassRoot extends StatefulComponent<LightVelaGlassViewModel, LightVelaState> {
  private readonly themeStore = new GlassThemeStore(lightGlassTheme());
  private readonly chatScrollRef = new ElementRef<ScrollViewInteractive>();
  private currentTheme: GlassTheme = lightGlassTheme();
  private lastDark: boolean | null = null;
  private lastSnapshotChatId: string | null = null;
  private chatViewportHeight = 0;
  private chatContentHeight = 0;
  private chatOffsetY = 0;
  private chatFollowing = true;

  state: LightVelaState = {
    inConversation: false,
    activeTab: 'chat',
    draftText: '',
    localChatId: null,
    showJumpToLatest: false,
  };

  private get maxChatOffset(): number {
    return Math.max(0, this.chatContentHeight - this.chatViewportHeight);
  }

  private scrollToLatest(animated: boolean): void {
    const el = this.chatScrollRef.single();
    const y = this.maxChatOffset;
    this.chatFollowing = true;
    this.chatOffsetY = y;
    if (this.state.showJumpToLatest) {
      this.setState({ showJumpToLatest: false });
    }
    if (!el) return;
    const targetY = el.getAttribute('contentOffsetY') === y ? y + 0.01 : y;
    el.setAttributes({ contentOffsetX: 0, contentOffsetY: targetY, contentOffsetAnimated: animated });
  }

  private updateJumpState(): void {
    const dist = this.maxChatOffset - this.chatOffsetY;
    const show = this.maxChatOffset > 24 && dist > 80;
    if (dist <= 80) this.chatFollowing = true;
    if (show !== this.state.showJumpToLatest) {
      this.setState({ showJumpToLatest: show });
    }
  }

  private handleChatScroll = (event: { y: number }): void => {
    const prevY = this.chatOffsetY;
    this.chatOffsetY = event.y;
    if (event.y < Math.min(prevY, this.maxChatOffset) - 4) {
      this.chatFollowing = false;
    }
    this.updateJumpState();
  };

  private handleChatLayout = (frame: { height: number }): void => {
    if (frame.height > 0 && frame.height !== this.chatViewportHeight) {
      this.chatViewportHeight = frame.height;
      if (this.chatFollowing) this.scrollToLatest(false);
      else this.updateJumpState();
    }
  };

  private handleChatContentSize = (size: { height: number }): void => {
    const prevMax = this.maxChatOffset;
    this.chatContentHeight = size.height;
    if (this.maxChatOffset > 0 && (this.chatFollowing || prevMax - this.chatOffsetY <= 80)) {
      this.scrollToLatest(prevMax > 0);
    } else {
      this.updateJumpState();
    }
  };

  private emitCommand(cmd: Record<string, unknown>): void {
    this.viewModel.onEvent?.('command', JSON.stringify(cmd));
  }

  private syncTheme(dark: boolean): GlassTheme {
    if (this.lastDark !== dark) {
      this.lastDark = dark;
      this.currentTheme = dark ? darkGlassTheme() : lightGlassTheme();
      this.themeStore.set(this.currentTheme);
    }
    return this.currentTheme;
  }

  private handleSelectTab = (index: number): void => {
    const tab = TABS[index];
    if (!tab) return;
    this.setState({ activeTab: tab.id, inConversation: false });
    this.emitCommand({ type: 'selectTab', tab: tab.id });
  };

  private handleOpenSession = (chatId: string): void => {
    this.setState({ inConversation: true, localChatId: chatId });
    this.emitCommand({ type: 'selectSession', chatId });
    this.emitCommand({ type: 'conversationVisibility', visible: true, chatId });
  };

  private handleBackToInbox = (): void => {
    this.setState({ inConversation: false });
    this.emitCommand({ type: 'conversationVisibility', visible: false });
  };

  private handleNewConversation = (): void => {
    this.setState({ inConversation: true, localChatId: null, draftText: '' });
    this.emitCommand({ type: 'newConversation' });
    this.emitCommand({ type: 'conversationVisibility', visible: true, chatId: null });
  };

  private handleOpenSettings = (): void => {
    this.emitCommand({ type: 'openLeaf', route: 'account', title: '设置' });
  };

  private handleSend = (): void => {
    const text = this.state.draftText.trim();
    if (!text) return;
    this.setState({ draftText: '' });
    this.emitCommand({ type: 'sendMessage', text });
  };

  onRender(): void {
    const parsed = parseRoot(this.viewModel.rootJson);
    const snap = parsed.snapshot ?? {};
    const dark = Boolean(snap.isDark);
    const theme = this.syncTheme(dark);

    const safeTop = Math.max(24, this.viewModel.safeAreaTop ?? 0);
    const safeBottom = Math.max(12, this.viewModel.safeAreaBottom ?? 0);
    const keyboardInset = Math.max(0, this.viewModel.keyboardInset ?? 0);

    const snapshotChatId = snap.activeChatId ?? null;
    if (snapshotChatId && snapshotChatId !== this.lastSnapshotChatId && this.state.inConversation) {
      this.lastSnapshotChatId = snapshotChatId;
    }

    const activeTab = snap.activeTab || this.state.activeTab || 'chat';
    const inConv = this.state.inConversation && activeTab === 'chat';
    const headerHeight = 52;
    const headerTotal = safeTop + headerHeight + 8;
    const tabBarTotal = 64 + safeBottom;
    const composerBottom = keyboardInset > 0 ? keyboardInset + 8 : safeBottom + 10;

    const ink = theme.primaryText;
    const secondary = theme.secondaryText;
    const muted = theme.secondaryText;
    const accent = theme.accent;

    <GlassThemeProvider value={this.themeStore}>
      <view width="100%" height="100%" backgroundColor={dark ? '#0B0F1F' : '#EDE6FA'}>
        {/* 1. Full-bleed GPU Tahoe MeshGradient wallpaper in Background pass */}
        <MeshGradient
          compositorLayer="background"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          meshColors={theme.wallpaper}
        />

        {/* 2. Scrollable Content Layer (renders behind floating glass chrome so glass refracts real text!) */}
        <view position="absolute" left={0} right={0} top={0} bottom={0}>
          {inConv
            ? this.renderChatStream(snap, theme, headerTotal, composerBottom + 76, ink, secondary, muted, accent, dark)
            : activeTab === 'home'
              ? this.renderHomeTab(snap, theme, headerTotal, tabBarTotal + 20, ink, secondary, muted)
              : activeTab === 'creative'
                ? this.renderCreativeTab(snap, theme, headerTotal, tabBarTotal + 20, ink, secondary, muted)
                : activeTab === 'automation'
                  ? this.renderAutomationTab(snap, theme, headerTotal, tabBarTotal + 20, ink, secondary, muted)
                  : this.renderInboxTab(snap, theme, headerTotal, tabBarTotal + 20, ink, secondary, muted, accent)}
        </view>

        {/* 3. Floating Top Liquid Glass Chrome (true Snell refraction over scrolled content!) */}
        <view
          position="absolute"
          left={14}
          right={14}
          top={safeTop + 4}
          height={headerHeight}
          flexDirection="row"
          alignItems="center"
          justifyContent="space-between"
          gap={10}
        >
          {inConv ? (
            <GlassIconButton
              icon="chevronLeft"
              accessibilityLabel="返回对话列表"
              size={42}
              mergeGroup={1}
              onTap={this.handleBackToInbox}
            />
          ) : (
            <GlassIconButton
              icon="plus"
              accessibilityLabel="新建对话"
              size={42}
              mergeGroup={1}
              onTap={this.handleNewConversation}
            />
          )}

          <LiquidGlass
            {...GlassMaterials.chip}
            glassTint={theme.surfaceTint}
            height={42}
            flexShrink={1}
            borderRadius={21}
            paddingLeft={18}
            paddingRight={18}
            alignItems="center"
            justifyContent="center"
            mergeGroup={1}
          >
            <label
              value={inConv ? (snap.activeChatTitle || '新对话') : (snap.activeBotName || 'LightVela')}
              font={systemSemiboldFont(15.5)}
              color={ink}
              numberOfLines={1}
            />
          </LiquidGlass>

          <GlassIconButton
            icon="star"
            accessibilityLabel="设置与账号"
            size={42}
            mergeGroup={1}
            onTap={this.handleOpenSettings}
          />
        </view>

        {/* 3.5 Floating Jump-to-Latest Liquid Glass Droplet fused with composer via mergeGroup=1 */}
        {inConv && this.state.showJumpToLatest ? (
          <view position="absolute" right={16} bottom={composerBottom + 60}>
            <GlassPillButton
              label="跳到最新"
              icon="chevronDown"
              role="accent"
              mergeGroup={1}
              onTap={() => this.scrollToLatest(true)}
            />
          </view>
        ) : null}

        {/* 4. Floating Bottom Chrome: GlassTextArea Composer (in chat) or GlassTabBar (in top tabs) */}
        {inConv ? (
          <view
            position="absolute"
            left={14}
            right={14}
            bottom={composerBottom}
            flexDirection="row"
            alignItems="flex-end"
            gap={10}
          >
            <view flexGrow={1} flexShrink={1}>
              <GlassTextArea
                value={this.state.draftText}
                placeholder={parsed.chatPlaceholder || '输入消息，体验单画布真折射玻璃…'}
                minLines={1}
                maxLines={5}
                closesOnReturn={false}
                onChange={text => this.setState({ draftText: text })}
                onReturn={() => this.handleSend()}
              />
            </view>
            <GlassIconButton
              icon="arrowUp"
              accessibilityLabel="发送"
              role={this.state.draftText.trim().length > 0 ? 'accent' : 'normal'}
              size={GLASS_CONTROL_SIZES.textField.height}
              enabled={this.state.draftText.trim().length > 0}
              onTap={this.handleSend}
            />
          </view>
        ) : (
          <view
            position="absolute"
            left={16}
            right={16}
            bottom={safeBottom + 4}
          >
            <GlassTabBar
              items={TABS.map(t => t.item)}
              selectedIndex={Math.max(0, TABS.findIndex(t => t.id === activeTab))}
              showsIcons={true}
              onChange={this.handleSelectTab}
            />
          </view>
        )}
      </view>
    </GlassThemeProvider>;
  }

  private renderInboxTab(
    snap: ParsedSnapshot,
    theme: GlassTheme,
    topPad: number,
    bottomPad: number,
    ink: string,
    secondary: string,
    muted: string,
    accent: string,
  ): void {
    const entries = (snap.inboxEntries ?? []).filter(e => e && (e.chatId || e.id || e.title));
    <scroll width="100%" height="100%" showsVerticalScrollIndicator={false}>
      <view
        width="100%"
        paddingTop={topPad + 6}
        paddingBottom={bottomPad + 24}
        paddingLeft={16}
        paddingRight={16}
        gap={12}
      >
        <view flexDirection="row" alignItems="center" justifyContent="space-between" paddingLeft={4} paddingRight={4}>
          <label value="最近对话" font={systemSemiboldFont(22)} color={ink} />
          <GlassPillButton
            label="新对话"
            icon="plus"
            role="accent"
            onTap={this.handleNewConversation}
          />
        </view>

        {entries.length === 0 ? (
          <LiquidGlass
            {...GlassMaterials.card}
            glassTint={theme.surfaceTint}
            width="100%"
            borderRadius={GLASS_METRICS.radius.card}
            padding={24}
            alignItems="center"
            gap={10}
          >
            <label
              value={snap.inboxLoading ? '正在同步对话…' : '暂无对话记录'}
              font={systemSemiboldFont(16)}
              color={ink}
            />
            <label
              value="点击右上角 + 立即开启全新 Liquid Glass 对话"
              font={systemFont(13.5)}
              color={secondary}
            />
          </LiquidGlass>
        ) : (
          <LiquidGlass
            {...GlassMaterials.card}
            glassTint={theme.surfaceTint}
            width="100%"
            borderRadius={GLASS_METRICS.radius.card}
            paddingTop={6}
            paddingBottom={6}
          >
            {entries.map((entry, idx) => {
              const cid = entry.chatId || entry.id || entry.key || `row-${idx}`;
              const title = entry.title || '未命名对话';
              const sub = entry.preview || entry.subtitle || '';
              return (
                <view key={cid} width="100%">
                  {idx > 0 ? (
                    <view height={0.5} marginLeft={16} marginRight={16} backgroundColor={theme.railFill} />
                  ) : null}
                  <GlassPlatter
                    width="100%"
                    flat={true}
                    paddingLeft={16}
                    paddingRight={16}
                    paddingTop={13}
                    paddingBottom={13}
                    onTap={() => {
                      if (entry.chatId || entry.id) {
                        this.handleOpenSession(entry.chatId || entry.id!);
                      }
                    }}
                  >
                    <view width="100%" flexDirection="row" alignItems="center" gap={12}>
                      <view
                        width={40}
                        height={40}
                        borderRadius={14}
                        backgroundColor={accent}
                        alignItems="center"
                        justifyContent="center"
                        flexShrink={0}
                      >
                        <label value={title.slice(0, 1).toUpperCase()} font={systemSemiboldFont(16)} color="#FFFFFF" />
                      </view>
                      <view flexGrow={1} flexShrink={1} gap={3}>
                        <view flexDirection="row" alignItems="center" justifyContent="space-between" gap={8}>
                          <label value={title} font={systemSemiboldFont(15.5)} color={ink} numberOfLines={1} flexShrink={1} />
                          {entry.timeText ? (
                            <label value={entry.timeText} font={systemFont(12)} color={muted} />
                          ) : null}
                        </view>
                        {sub ? (
                          <label value={sub} font={systemFont(13.5)} color={secondary} numberOfLines={1} />
                        ) : null}
                      </view>
                    </view>
                  </GlassPlatter>
                </view>
              );
            })}
          </LiquidGlass>
        )}
      </view>
    </scroll>;
  }

  private renderChatStream(
    snap: ParsedSnapshot,
    theme: GlassTheme,
    topPad: number,
    bottomPad: number,
    ink: string,
    secondary: string,
    muted: string,
    accent: string,
    dark: boolean,
  ): void {
    const items = snap.chatItems ?? [];
    <scroll
      ref={this.chatScrollRef}
      width="100%"
      height="100%"
      showsVerticalScrollIndicator={false}
      bounces={true}
      onLayout={this.handleChatLayout}
      onContentSizeChange={this.handleChatContentSize}
      onScroll={this.handleChatScroll}
      onScrollEnd={this.handleChatScroll}
    >
      <view
        width="100%"
        paddingTop={topPad + 8}
        paddingBottom={bottomPad + 20}
        paddingLeft={16}
        paddingRight={16}
        gap={12}
      >
        {items.length === 0 ? (
          <view width="100%" paddingTop={60} alignItems="center" gap={8}>
            <label value={snap.activeBotName || 'LightVela'} font={systemSemiboldFont(24)} color={ink} />
            <label value="单画布 Vulkan 1.1 Liquid Glass 已就绪，发条消息试试折射吧" font={systemFont(14)} color={secondary} />
          </view>
        ) : (
          items.map((item, idx) => {
            const text = extractMessageText(item);
            if (!text) return null;
            const isUser = item.appearance === 'user-bubble' || item.appearance === 'im-outgoing' || item.role === 'user';
            return (
              <view
                key={item.id || item.key || `msg-${idx}`}
                width="100%"
                alignItems={isUser ? 'flex-end' : 'flex-start'}
                gap={4}
              >
                <LiquidGlass
                  {...(isUser ? GlassMaterials.chip : GlassMaterials.card)}
                  glassTint={theme.surfaceTint}
                  maxWidth="86%"
                  borderRadius={20}
                  paddingLeft={15}
                  paddingRight={15}
                  paddingTop={11}
                  paddingBottom={11}
                >
                  <label
                    value={text}
                    font={systemFont(15)}
                    color={ink}
                    numberOfLines={0}
                  />
                </LiquidGlass>
                {!isUser && (item.aiGeneratedLabel || snap.aiGeneratedLabel) ? (
                  <label
                    value={item.aiGeneratedLabel || snap.aiGeneratedLabel || ''}
                    font={systemFont(11)}
                    color={muted}
                  />
                ) : null}
              </view>
            );
          })
        )}
        {snap.isStreaming ? (
          <view paddingLeft={6}>
            <label value="正在生成回复…" font={systemMediumFont(13)} color={accent} />
          </view>
        ) : null}
      </view>
    </scroll>;
  }

  private renderHomeTab(
    snap: ParsedSnapshot,
    theme: GlassTheme,
    topPad: number,
    bottomPad: number,
    ink: string,
    secondary: string,
    muted: string,
  ): void {
    const groups = snap.homeActivityGroups ?? [];
    <scroll width="100%" height="100%" showsVerticalScrollIndicator={false}>
      <view width="100%" paddingTop={topPad + 6} paddingBottom={bottomPad + 24} paddingLeft={16} paddingRight={16} gap={14}>
        <label value="伙伴动态" font={systemSemiboldFont(22)} color={ink} />
        {groups.length === 0 ? (
          <LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={20}>
            <label value="暂无最新动态" font={systemFont(14)} color={secondary} />
          </LiquidGlass>
        ) : (
          groups.map((g, gi) => (
            <LiquidGlass key={g.id || `hg-${gi}`} {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={14} gap={10}>
              {g.title ? <label value={g.title} font={systemSemiboldFont(15)} color={ink} /> : null}
              {(g.rows ?? []).map((r, ri) => (
                <view key={r.id || `hr-${ri}`} gap={2}>
                  <label value={r.title || ''} font={systemMediumFont(14.5)} color={ink} numberOfLines={2} />
                  {r.detail ? <label value={r.detail} font={systemFont(12.5)} color={muted} numberOfLines={1} /> : null}
                </view>
              ))}
            </LiquidGlass>
          ))
        )}
      </view>
    </scroll>;
  }

  private renderCreativeTab(
    snap: ParsedSnapshot,
    theme: GlassTheme,
    topPad: number,
    bottomPad: number,
    ink: string,
    secondary: string,
    muted: string,
  ): void {
    const items = snap.creativeItems ?? [];
    <scroll width="100%" height="100%" showsVerticalScrollIndicator={false}>
      <view width="100%" paddingTop={topPad + 6} paddingBottom={bottomPad + 24} paddingLeft={16} paddingRight={16} gap={14}>
        <label value="创作空间" font={systemSemiboldFont(22)} color={ink} />
        {items.length === 0 ? (
          <LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={20}>
            <label value="暂无创作作品" font={systemFont(14)} color={secondary} />
          </LiquidGlass>
        ) : (
          items.map((it, idx) => (
            <LiquidGlass key={it.id || `cr-${idx}`} {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={16} gap={4}>
              <label value={it.title || '未命名作品'} font={systemSemiboldFont(15.5)} color={ink} numberOfLines={1} />
              {it.subtitle ? <label value={it.subtitle} font={systemFont(13)} color={muted} numberOfLines={2} /> : null}
            </LiquidGlass>
          ))
        )}
      </view>
    </scroll>;
  }

  private renderAutomationTab(
    snap: ParsedSnapshot,
    theme: GlassTheme,
    topPad: number,
    bottomPad: number,
    ink: string,
    secondary: string,
    muted: string,
  ): void {
    const jobs = snap.automations ?? [];
    <scroll width="100%" height="100%" showsVerticalScrollIndicator={false}>
      <view width="100%" paddingTop={topPad + 6} paddingBottom={bottomPad + 24} paddingLeft={16} paddingRight={16} gap={14}>
        <label value="定时任务" font={systemSemiboldFont(22)} color={ink} />
        {jobs.length === 0 ? (
          <LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={20}>
            <label value="暂无定时任务" font={systemFont(14)} color={secondary} />
          </LiquidGlass>
        ) : (
          jobs.map((job, idx) => (
            <LiquidGlass key={job.id || `auto-${idx}`} {...GlassMaterials.card} glassTint={theme.surfaceTint} width="100%" borderRadius={GLASS_METRICS.radius.card} padding={16} gap={4}>
              <label value={job.name || '未命名任务'} font={systemSemiboldFont(15.5)} color={ink} numberOfLines={1} />
              <label value={`${job.schedule || ''} · ${job.paused ? '已暂停' : '运行中'}`} font={systemFont(13)} color={muted} />
            </LiquidGlass>
          ))
        )}
      </view>
    </scroll>;
  }
}
