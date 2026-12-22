import { __v, Component } from '../valdi_core_shim.mjs';
import { meshPresets } from './tokens.js';

/**
 * First-class OKLab 3x3 Fluid MeshGradient Backdrop component.
 * Consumes meshPresets from tokens.js (100% token-driven across WebGPU / Metal / Vulkan).
 */
export class MeshBackdrop extends Component {
    onRender() {
        const { preset = 'aurora', ribbons = true } = this.viewModel;
        const cfg = meshPresets[preset] || meshPresets.aurora;
        __v('mesh-backdrop', {
            position: 'absolute',
            top: 0,
            left: 0,
            right: 0,
            bottom: 0,
            palette: cfg.palette,
            points: cfg.points,
            fallbackColor: cfg.fallback,
            touchEnabled: false,
            accessibilityNavigation: 'ignored',
        }, () => {
            if (ribbons && cfg.ribbons) {
                cfg.ribbons.forEach((rb, i) => {
                    __v('view', {
                        key: `rb-${i}`,
                        position: 'absolute',
                        top: rb.top,
                        left: rb.left,
                        width: rb.width,
                        height: rb.height,
                        borderRadius: rb.height * 0.5,
                        backgroundColor: rb.c1,
                        backgroundColor2: rb.c2,
                        gradientAngle: 0.0,
                        squircleN: 2.0,
                        touchEnabled: false,
                        accessibilityNavigation: 'ignored',
                    });
                });
            }
        });
    }
}
