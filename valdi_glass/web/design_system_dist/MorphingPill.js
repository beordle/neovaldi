import { __v, StatefulComponent } from '../valdi_core_shim.mjs';
import { GlassPanel } from './GlassPanel.js';
import { GlassGroup } from './GlassGroup.js';
import { IconBadge } from './IconBadge.js';
import { Icon } from './Icon.js';
import { Slider } from './Slider.js';
import { motion, radii, space, themeTokens, type } from './tokens.js';
import { triggerHaptic } from './haptics.js';

/**
 * Killer Interactive Component #1: MorphingPill (灵动胶囊).
 * Seamlessly morphs between icon (56x56) <-> pill (248x54) <-> expanded panel (348x168)
 * with spring physics + liquid-bridged satellite droplet inside <GlassGroup>.
 */
export class MorphingPill extends StatefulComponent {
    state = {
        mode: 'pill', // 'icon' | 'pill' | 'expanded'
        playing: true,
        progress: 42,
        satelliteDetached: false,
    };

    cycleMode(nextMode) {
        triggerHaptic('selection');
        const target = nextMode || (this.state.mode === 'icon' ? 'pill' : this.state.mode === 'pill' ? 'expanded' : 'icon');
        this.animate(motion.springNav, () => {
            this.setState({ mode: target });
        });
    }

    toggleDetach() {
        triggerHaptic('light');
        // Elastic snap-off spring rebound (Dynamic Island separation!)
        this.animate({ stiffness: 460, damping: 20 }, () => {
            this.setState({ satelliteDetached: !this.state.satelliteDetached });
        });
    }

    onRender() {
        const { theme = 'aurora', dark = true } = this.viewModel;
        const c = themeTokens(theme);
        const { mode, playing, progress, satelliteDetached } = this.state;

        const isIcon = mode === 'icon';
        const isExpanded = mode === 'expanded';
        const pillW = isIcon ? 56 : isExpanded ? 348 : 252;
        const pillH = isExpanded ? 168 : 56;
        const gap = satelliteDetached ? 40 : 6;

        __v('view', { gap: space.md, alignItems: 'center', width: '100%' }, () => {
            __v(GlassGroup, { nested: false, flexDirection: 'row', alignItems: 'center', gap }, () => {
                __v(GlassPanel, {
                    variant: isExpanded ? 'card' : 'capsule',
                    dark,
                    width: pillW,
                    height: pillH,
                    borderRadius: isExpanded ? radii.card : radii.pill,
                    paddingLeft: isIcon ? 0 : 14,
                    paddingRight: isIcon ? 0 : 14,
                    paddingTop: isExpanded ? 16 : 0,
                    paddingBottom: isExpanded ? 14 : 0,
                    justifyContent: isExpanded ? 'space-between' : 'center',
                    alignItems: isIcon ? 'center' : 'stretch',
                    onTap: () => this.cycleMode(),
                }, () => {
                    if (isIcon) {
                        __v(IconBadge, { icon: 'sparkle', tone: 'coral', size: 32, glow: true, dark });
                    } else if (!isExpanded) {
                        __v('view', { flexDirection: 'row', alignItems: 'center', gap: 10 }, () => {
                            __v(IconBadge, { icon: 'sunMax', tone: 'coral', size: 32, glow: playing, dark });
                            __v('view', { flexGrow: 1, flexShrink: 1, gap: 1 }, () => {
                                __v('label', { value: 'Tahoe Horizon', font: type.label, color: c.ink, numberOfLines: 1 });
                                __v('label', { value: playing ? 'Playing · Spatial Audio' : 'Paused · Tap to Expand', font: type.micro, color: c.muted, numberOfLines: 1 });
                            });
                            __v('view', { width: 8, height: 8, borderRadius: 4, backgroundColor: playing ? c.success : c.warning });
                        });
                    } else {
                        __v('view', { flexDirection: 'row', alignItems: 'center', gap: 12 }, () => {
                            __v(IconBadge, { icon: 'sunMax', tone: 'coral', size: 48, radius: radii.md, glow: true, dark });
                            __v('view', { flexGrow: 1, flexShrink: 1, gap: 2 }, () => {
                                __v('label', { value: 'Tahoe Horizon', font: type.section, color: c.ink, numberOfLines: 1 });
                                __v('label', { value: 'Valdi-Glass Spatial · 120Hz Lossless', font: type.caption, color: c.muted, numberOfLines: 1 });
                            });
                            __v('view', {
                                width: 34, height: 34, borderRadius: radii.pill,
                                backgroundColor: c.trackSoft,
                                alignItems: 'center', justifyContent: 'center',
                                onTap: () => { triggerHaptic('light'); this.setState({ playing: !playing }); },
                            }, () => {
                                __v('label', { value: playing ? '❚❚' : '▶', font: type.caption, color: c.ink });
                            });
                        });
                        __v(Slider, {
                            id: 'morph-pill-scrub',
                            label: '播放进度',
                            value: progress,
                            min: 0,
                            max: 100,
                            step: 1,
                            dark,
                            onChange: (v) => this.setState({ progress: v }),
                        });
                        __v('view', { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }, () => {
                            __v('label', { value: `01:${String(Math.floor(progress * 0.59)).padStart(2, '0')}`, font: type.micro, color: c.muted });
                            __v('label', { value: 'Tap capsule to collapse', font: type.micro, color: c.muted });
                            __v('label', { value: '03:48', font: type.micro, color: c.muted });
                        });
                    }
                });

                // Satellite Liquid Droplet (merges via smin_cubic_grad or snaps off with spring rebound!)
                !isExpanded && __v(GlassPanel, {
                    variant: 'capsule',
                    dark,
                    width: 56,
                    height: 56,
                    borderRadius: radii.pill,
                    alignItems: 'center',
                    justifyContent: 'center',
                    onTap: () => this.toggleDetach(),
                }, () => {
                    __v(Icon, { name: satelliteDetached ? 'plus' : 'check', size: 18, color: satelliteDetached ? c.accent : c.success });
                });
            });

            __v('label', {
                value: `状态：${mode.toUpperCase()} · 点击主胶囊无级变形（图标 ↔ 药丸 ↔ 面板），点击右侧水滴拉断/融合液桥`,
                font: type.caption,
                color: c.muted,
                textAlign: 'center',
            });
        });
    }
}
