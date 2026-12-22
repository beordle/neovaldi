import { IconName } from './Icon';
import { ColorTokens } from './tokens';

export type LabPageId =
  | 'foundation'
  | 'button'
  | 'toggle-stepper'
  | 'slider'
  | 'segmented'
  | 'textfield'
  | 'tabbar'
  | 'page-control'
  | 'bento-explore'
  | 'settings-group'
  | 'banner'
  | 'overlays'
  | 'empty-state'
  | 'example'
  | 'model';

export type CatalogItem = {
  id: LabPageId;
  title: string;
  subtitle: string;
  icon: IconName;
};

export type CatalogSection = {
  title: string;
  items: readonly CatalogItem[];
};

export const catalogSections: readonly CatalogSection[] = [
  {
    title: 'Foundation 基础规范',
    items: [
      { id: 'foundation', title: 'Tokens & Glass', subtitle: '色板、字阶、圆角与液态玻璃', icon: 'sparkle' },
    ],
  },
  {
    title: 'Controls 基础控件',
    items: [
      { id: 'button', title: 'Button', subtitle: '主按钮、次按钮、危险态与禁用', icon: 'plus' },
      { id: 'toggle-stepper', title: 'Toggle & Stepper', subtitle: '开关与胶囊步进器', icon: 'toggle' },
      { id: 'slider', title: 'Slider & Progress', subtitle: '滑块、端点图标与进度条', icon: 'slider' },
      { id: 'segmented', title: 'Segmented Control', subtitle: '分段选择与触控拖动', icon: 'segmented' },
      { id: 'textfield', title: 'TextField', subtitle: '文本、密码显隐、URL 与校验', icon: 'textfield' },
    ],
  },
  {
    title: 'Navigation & Lists 导航与列表',
    items: [
      { id: 'tabbar', title: 'TabBar', subtitle: '悬浮液态玻璃底栏与角标', icon: 'tabbar' },
      { id: 'page-control', title: 'PageControl', subtitle: '圆点分页指示器', icon: 'pagecontrol' },
      { id: 'bento-explore', title: 'Explore Bento & Carousel', subtitle: '胶囊轮播、1:1 桌面缩略图与双列卡片', icon: 'sparkle' },
      { id: 'settings-group', title: 'SettingsGroup', subtitle: '分组容器、设置行与分隔线', icon: 'list' },
    ],
  },
  {
    title: 'Overlays & Feedback 弹层与反馈',
    items: [
      { id: 'banner', title: 'Banner', subtitle: '多语义状态横幅与操作', icon: 'info' },
      { id: 'overlays', title: 'ActionSheet & Dialog', subtitle: '操作面板与确认弹层', icon: 'sheet' },
      { id: 'empty-state', title: 'EmptyState', subtitle: '居中空状态与主操作', icon: 'sparkle' },
    ],
  },
  {
    title: 'Templates 业务样板',
    items: [
      { id: 'example', title: '工作区设置', subtitle: '多级导航、通知与移除确认', icon: 'home' },
      { id: 'model', title: '模型配置', subtitle: 'Vela ModelPicker 视觉预览', icon: 'gear' },
    ],
  },
];

export function colorSwatches(c: ColorTokens): ReadonlyArray<{ name: string; value: string; textLight?: boolean }> {
  return [
    { name: 'Canvas', value: c.canvas },
    { name: 'Surface', value: c.surface },
    { name: 'Recessed', value: c.recessed },
    { name: 'Accent', value: c.accent, textLight: true },
    { name: 'Success', value: c.success, textLight: true },
    { name: 'Danger', value: c.danger, textLight: true },
  ];
}
