import { __v, Component } from '../valdi_core_shim.mjs';

/**
 * First-class Arbitrary-Shape JFA Liquid Glass component (<jfa-glass>).
 * Uses 7-pass RGBA32F Jump Flooding with subpixel isocontour projection,
 * multi-scale smooth normal decoupling, and dual-layer Apple Brim Outline glow.
 */
export class JfaGlass extends Component {
    onRender() {
        const {
            size = 96,
            width,
            height,
            bevel = 18,
            refract = 26,
            blurLod = 0.55,
            rim = 1.25,
            sat = 1.62,
            edr = 1.75,
            lift = 0.03,
            tint = 'rgba(242, 248, 255, 0.14)',
            ...rest
        } = this.viewModel;
        __v('jfa-glass', {
            width: width ?? size,
            height: height ?? size,
            glassBevel: bevel,
            glassRefract: refract,
            glassBlurLod: blurLod,
            glassRim: rim,
            glassSat: sat,
            glassEdr: edr,
            glassLift: lift,
            glassTintColor: tint,
            accessibilityNavigation: 'ignored',
            ...rest,
        });
    }
}
