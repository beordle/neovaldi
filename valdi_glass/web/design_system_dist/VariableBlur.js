import { __v, Component } from '../valdi_core_shim.mjs';

/**
 * First-class Apple iOS 26 Progressive Variable Blur edge component (<var-blur>).
 * Uses the 4-tap diagonal reconstruction + alpha-normalized var_blur_fs shader.
 */
export class VariableBlur extends Component {
    onRender() {
        const {
            direction = 'top',
            maxBlurLod = 1.85,
            tintColor,
            ...rest
        } = this.viewModel;
        __v('var-blur', {
            direction,
            maxBlurLod,
            tintColor,
            touchEnabled: false,
            accessibilityNavigation: 'ignored',
            ...rest,
        });
    }
}
