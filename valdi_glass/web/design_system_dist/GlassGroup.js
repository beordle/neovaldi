import { __v, Component } from '../valdi_core_shim.mjs';
import { getActiveMaterial } from './tokens.js';

/**
 * Liquid Glass smooth-union container (<glass-group>).
 * Respects active Physical Material Gene: fluid materials (liquid/opal) fuse via smin_cubic_grad,
 * while rigid materials (crystal/acrylic) keep crisp independent optical facets.
 */
export class GlassGroup extends Component {
    onRender() {
        const { nested, mergeGroup, material, ...rest } = this.viewModel;
        const mat = getActiveMaterial(material);
        __v('glass-group', {
            glassNested: nested,
            mergeGroup: mat.allowMerge ? mergeGroup : 0,
            ...rest,
        }, () => {
            __v('slot', {});
        });
    }
}
