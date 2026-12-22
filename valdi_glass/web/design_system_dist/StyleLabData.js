export const catalogSections = [
    {
        title: 'Tahoe 26 液态玻璃',
        items: [
            { id: 'tahoe', title: 'Tahoe Showcase', subtitle: '控制中心、计算器与水滴融合', icon: 'sparkle', tone: 'coral' },
            { id: 'ai-aura', title: 'AI Intelligence Aura', subtitle: 'SiriUICore 流体极光与冲击波边框', icon: 'sparkle', tone: 'pink' },
            { id: 'stress', title: '4-Bg Stress Test', subtitle: '4 套物理介质 × 4 极端背景验收', icon: 'info', tone: 'violet' },
            { id: 'foundation', title: 'Tokens & Glass', subtitle: '色板、字阶、材质与动效令牌', icon: 'sunMax', tone: 'sky' },
        ],
    },
    {
        title: 'Controls 基础控件',
        items: [
            { id: 'button', title: 'Button', subtitle: '主按钮、次按钮、危险态与禁用', icon: 'plus', tone: 'blue' },
            { id: 'toggle-stepper', title: 'Toggle & Stepper', subtitle: '开关与胶囊步进器', icon: 'toggle', tone: 'emerald' },
            { id: 'slider', title: 'Slider & Progress', subtitle: '滑块、端点图标与进度条', icon: 'slider', tone: 'amber' },
            { id: 'segmented', title: 'Segmented Control', subtitle: '分段选择与触控拖动', icon: 'segmented', tone: 'violet' },
            { id: 'textfield', title: 'TextField', subtitle: '文本、密码显隐、URL 与校验', icon: 'textfield', tone: 'pink' },
        ],
    },
    {
        title: 'Navigation & Lists 导航与列表',
        items: [
            { id: 'tabbar', title: 'TabBar', subtitle: '悬浮液态玻璃底栏与角标', icon: 'tabbar', tone: 'teal' },
            { id: 'page-control', title: 'PageControl', subtitle: '圆点分页指示器', icon: 'pagecontrol', tone: 'indigo' },
            { id: 'bento-explore', title: 'Explore Bento & Carousel', subtitle: '胶囊轮播、1:1 桌面缩略图与双列卡片', icon: 'sparkle', tone: 'rose' },
            { id: 'settings-group', title: 'SettingsGroup', subtitle: '分组容器、设置行与分隔线', icon: 'list', tone: 'slate' },
        ],
    },
    {
        title: 'Overlays & Feedback 弹层与反馈',
        items: [
            { id: 'banner', title: 'Banner', subtitle: '多语义状态横幅与操作', icon: 'info', tone: 'cyan' },
            { id: 'overlays', title: 'ActionSheet & Dialog', subtitle: '操作面板与确认弹层', icon: 'sheet', tone: 'purple' },
            { id: 'empty-state', title: 'EmptyState', subtitle: '居中空状态与主操作', icon: 'sparkle', tone: 'gold' },
        ],
    },
    {
        title: 'Templates 业务样板',
        items: [
            { id: 'example', title: '工作区设置', subtitle: '多级导航、通知与移除确认', icon: 'home', tone: 'green' },
            { id: 'model', title: '模型配置', subtitle: 'Vela ModelPicker 视觉预览', icon: 'gear', tone: 'royal' },
        ],
    },
];
export function colorSwatches(c) {
    return [
        { name: 'Surface', value: c.surface },
        { name: 'Recessed', value: c.recessed },
        { name: 'Accent', value: c.accent, textLight: true },
        { name: 'Success', value: c.success, textLight: true },
        { name: 'Warning', value: c.warning, textLight: true },
        { name: 'Danger', value: c.danger, textLight: true },
    ];
}
