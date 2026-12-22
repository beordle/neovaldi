import { __v, AnimationCurve, StatefulComponent } from '../valdi_core_shim.mjs';
import { GlassPanel } from './GlassPanel.js';
import { Button } from './Button.js';
import { Icon } from './Icon.js';
import { triggerHaptic } from './haptics.js';
import { elevation, motion, radii, space, themeColors, type } from './tokens.js';

/**
 * Killer Interactive Component #2: InteractiveGlassSheet (跟手液态玻璃抽屉).
 * Pull down continuously to modulate blur LOD, overlay opacity, and sheet scale in real time.
 */
export class InteractiveGlassSheet extends StatefulComponent {
    state = { entered: false, closing: false, dragY: 0 };
    dismissing = false;

    onCreate() {
        setTimeout(() => {
            if (this.isDestroyed()) return;
            this.animate(motion.springSheet, () => this.setState({ entered: true }));
        }, 16);
    }

    dismiss(cb) {
        if (this.dismissing) return;
        this.dismissing = true;
        this.animate({
            ...motion.overlay,
            curve: AnimationCurve.EaseIn,
            completion: () => { if (!this.isDestroyed() && cb) cb(); },
        }, () => this.setState({ entered: false, closing: true, dragY: 0 }));
    }

    onRender() {
        const { id = 'glass-sheet', title, message, actions = [], dark = true, onCancel } = this.viewModel;
        const { entered, dragY } = this.state;
        const c = themeColors(dark);
        const pullRatio = Math.max(0, Math.min(1, dragY / 240));
        // Linearly couple Blur LOD (1.55 -> 0.55), overlay dim, and subtle scale to finger drag!
        const liveBlur = 1.55 - pullRatio * 1.0;
        const overlayOp = entered ? Math.max(0, 1 - pullRatio * 0.85) : 0;
        const sheetScale = 1.0 - pullRatio * 0.05;

        __v('view', {
            position: 'absolute', top: 0, left: 0, right: 0, bottom: 0, zIndex: 12,
            justifyContent: 'flex-end', alignItems: 'center', padding: space.md, paddingBottom: space.lg,
        }, () => {
            __v('view', {
                position: 'absolute', top: 0, left: 0, right: 0, bottom: 0,
                backgroundColor: c.overlay,
                opacity: overlayOp,
                onTap: () => this.dismiss(onCancel),
                accessibilityNavigation: 'ignored',
            });

            __v(GlassPanel, {
                variant: 'dialog',
                dark: Boolean(dark),
                blurLod: liveBlur,
                accessibilityId: id,
                width: '100%',
                maxWidth: 460,
                borderRadius: radii.alert,
                padding: space.xl,
                gap: space.md,
                translationY: entered ? dragY : 420,
                scaleX: sheetScale,
                scaleY: sheetScale,
                boxShadow: elevation.sheet,
                onTap: () => {},
                onDrag: (ev) => {
                    if (ev.state === 2) {
                        if (this.state.dragY > 105) {
                            triggerHaptic('light');
                            this.dismiss(onCancel);
                        } else {
                            this.animate(motion.springSheet, () => this.setState({ dragY: 0 }));
                        }
                        return;
                    }
                    this.setState({ dragY: Math.max(0, ev.deltaY) });
                },
            }, () => {
                // Interactive Drag Handle Capsule
                __v('view', { alignItems: 'center', paddingBottom: 4 }, () => {
                    __v('view', { width: 42, height: 5, borderRadius: 3, backgroundColor: c.trackOff });
                });
                __v('view', { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }, () => {
                    __v('label', { value: title || 'Interactive Glass Sheet', font: type.title, color: c.ink });
                    __v('view', {
                        width: 32, height: 32, borderRadius: radii.pill, backgroundColor: c.trackSoft,
                        alignItems: 'center', justifyContent: 'center',
                        onTap: () => { triggerHaptic('light'); this.dismiss(onCancel); },
                    }, () => {
                        __v(Icon, { name: 'close', size: 15, color: c.ink });
                    });
                });
                message && __v('label', { value: message, font: type.detail, color: c.muted, numberOfLines: 0 });
                __v('label', {
                    value: `实时联动 · dragY=${Math.round(dragY)}pt · blurLod=${liveBlur.toFixed(2)} · scale=${sheetScale.toFixed(2)}`,
                    font: type.microBold,
                    color: c.accent,
                });
                actions.forEach((act) => {
                    __v(Button, {
                        key: act.id,
                        id: `${id}-${act.id}`,
                        title: act.title,
                        variant: act.destructive ? 'danger' : 'quiet',
                        dark,
                        onPress: () => this.dismiss(act.onPress),
                    });
                });
            });
        });
    }
}
