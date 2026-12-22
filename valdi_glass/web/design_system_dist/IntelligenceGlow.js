import { __v, StatefulComponent } from '../valdi_core_shim.mjs';
import { radii } from './tokens.js';
import { triggerHaptic } from './haptics.js';

/**
 * First-class Apple Intelligence Plasma Aura + EdgeLightFragment2 Shockwave Wrapper.
 * Wraps ANY button, TextField, card, or GlassPanel with the exact SiriUICore
 * 6-light 3-basis flowing aura + zero-exp rim_outline_lph cutout + tap shockwave burst.
 */
export class IntelligenceGlow extends StatefulComponent {
    state = {
        burstRadius: 0,
        burstX: 0.5,
        burstY: 0.5,
        boxW: 1,
        boxH: 1,
    };
    _raf = null;
    _burstStart = 0;

    onDestroy() {
        if (this._raf) clearTimeout(this._raf);
    }

    triggerBurst(nx = 0.5, ny = 0.5) {
        triggerHaptic('light');
        if (this._raf) clearTimeout(this._raf);
        this._burstStart = performance.now();
        this.setState({ burstX: nx, burstY: ny, burstRadius: 0.02 });
        const step = () => {
            if (this.isDestroyed()) return;
            const t = (performance.now() - this._burstStart) / 680;
            if (t >= 1.0) {
                this.setState({ burstRadius: 0 });
                this._raf = null;
                return;
            }
            // Ease-out expanding shockwave from touch point across border
            const eased = 1.0 - Math.pow(1.0 - t, 2.2);
            this.setState({ burstRadius: 0.02 + eased * 1.45 });
            this._raf = setTimeout(step, 16);
        };
        this._raf = setTimeout(step, 16);
    }

    onRender() {
        const {
            active = true,
            width = 18,
            power = 0.82,
            opacity = 0.95,
            borderRadius,
            tapToBurst = true,
            onTap,
            ...rest
        } = this.viewModel;
        const { burstRadius, burstX, burstY, boxW, boxH } = this.state;

        __v('view', {
            borderRadius: borderRadius ?? radii.group,
            aiAura: active ? {
                width,
                power,
                opacity,
                burstRadius,
                burstX,
                burstY,
            } : null,
            onLayout: (frame) => {
                if (frame.width > 0 && frame.height > 0 && (frame.width !== boxW || frame.height !== boxH)) {
                    this.setState({ boxW: frame.width, boxH: frame.height });
                }
            },
            onTap: (ev) => {
                if (tapToBurst && active) {
                    const nx = Math.max(0, Math.min(1, (ev && ev.x !== undefined ? ev.x : boxW * 0.5) / Math.max(boxW, 1)));
                    const ny = Math.max(0, Math.min(1, (ev && ev.y !== undefined ? ev.y : boxH * 0.5) / Math.max(boxH, 1)));
                    this.triggerBurst(nx, ny);
                }
                if (onTap) onTap(ev);
            },
            ...rest,
        }, () => {
            __v('slot', {});
        });
    }
}
