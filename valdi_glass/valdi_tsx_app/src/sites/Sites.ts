/** A made-up site, as someone would build one: what a miniature of it is drawn from. */
export interface Site {
  name: string;
  title: string;
  /** The page, its opening picture from and to, and what is written on the page. */
  page: string;
  from: string;
  to: string;
  ink: string;
}

export const SITES: readonly Site[] = [
  { name: '山野面包', title: '今天的面包\n五点出炉', page: '#fff6ea', from: '#f6a04d', to: '#d9603b', ink: '#3b2a20' },
  { name: '小岛民宿', title: '推开窗\n就是海', page: '#eef7fa', from: '#39b3c8', to: '#1c5f9e', ink: '#143043' },
  { name: '一间花店', title: '把春天\n送到门口', page: '#fdf0f4', from: '#f38fb0', to: '#b9447d', ink: '#4a1d33' },
  { name: '夜航电台', title: '零点以后\n慢慢说', page: '#14152a', from: '#5b4be0', to: '#1d1b52', ink: '#e6e4ff' },
  { name: '木作小铺', title: '一把椅子\n用一辈子', page: '#f5efe6', from: '#b98a5a', to: '#6a4a30', ink: '#33261a' },
  { name: '城市单车', title: '周末\n骑去郊外', page: '#eefaf0', from: '#4cc48a', to: '#177a63', ink: '#12382c' },
  { name: '慢读书房', title: '这个月\n读三本', page: '#f7f5ef', from: '#8c93a8', to: '#454d66', ink: '#262b3a' },
  { name: '青柠饮品', title: '第一口\n是夏天', page: '#f8fbe6', from: '#c3d94a', to: '#5f9a2c', ink: '#2c3b12' },
  { name: '极简相机', title: '少拍一点\n拍好一点', page: '#1b1b1d', from: '#e0563c', to: '#5e1b17', ink: '#f4efec' },
];

export const siteAt = (index: number): Site => SITES[((index % SITES.length) + SITES.length) % SITES.length];

/** The steps a site was made in, the newest first, and how much of the page is there after each. */
export const VERSIONS: readonly { label: string; when: string; parts: number; site: number }[] = [
  { label: '第 6 版', when: '刚刚 · 加了页脚', parts: 5, site: 0 },
  { label: '第 5 版', when: '10 分钟前 · 上了商品', parts: 4, site: 0 },
  { label: '第 4 版', when: '25 分钟前 · 换成暖橙色', parts: 3, site: 0 },
  { label: '第 3 版', when: '1 小时前 · 试过蓝色', parts: 3, site: 1 },
  { label: '第 2 版', when: '昨天 · 放了首屏', parts: 2, site: 6 },
  { label: '第 1 版', when: '昨天 · 一张白纸', parts: 1, site: 6 },
];
