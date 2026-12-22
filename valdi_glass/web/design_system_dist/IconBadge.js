import { __v, Component } from '../valdi_core_shim.mjs';
import { Icon } from './Icon.js';
import { badgeGradients, getActiveMaterial, themeColors } from './tokens.js';

/**
 * Apple 26 / Reminders-style continuous-curvature squircle icon badge.
 * Accepts a semantic `tone` key from tokens.badgeGradients (or explicit color/color2).
 */
export class IconBadge extends Component {
    onRender() {
        const {
            icon = 'sparkle',
            tone = 'sky',
            color,
            color2,
            iconColor,
            size = 30,
            iconSize,
            radius,
            glow = false,
            glowColor,
            dark = true,
        } = this.viewModel;
        const c = themeColors(dark);
        const grad = badgeGradients[tone] || badgeGradients.sky;
        const c1 = color || grad.c1;
        const c2 = color2 || (color ? color : grad.c2);
        const gc = glowColor || grad.glow;
        const mat = getActiveMaterial();
        const r = radius ?? Math.max(3, Math.round(size * 0.28 * mat.radiusScale));
        const iSz = iconSize ?? Math.round(size * 0.56);
        __v('view', {
            width: size,
            height: size,
            borderRadius: r,
            backgroundColor: c1,
            backgroundColor2: c2,
            gradientAngle: 0.785,
            borderWidth: 0.75,
            borderColor: c.badgeRim,
            boxShadow: glow ? `0 4px 14px ${gc}` : undefined,
            alignItems: 'center',
            justifyContent: 'center',
            accessibilityNavigation: 'ignored',
        }, () => {
            __v(Icon, { name: icon, size: iSz, color: iconColor || c.onAccent });
        });
    }
}
