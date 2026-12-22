import { __v, Component } from '../valdi_core_shim.mjs';
import { getActiveBacklight, getActiveMaterial, glassMaterials } from './tokens.js';

/**
 * First-class Liquid Glass container component.
 * Combines glassMaterials variant tokens + active Physical Material Gene (liquid / crystal / opal / acrylic).
 */
export class GlassPanel extends Component {
    onRender() {
        const {
            variant = 'card',
            material,
            dark = true,
            tint,
            nested,
            blurLod,
            refract,
            bevel,
            rim,
            sat,
            lift,
            edr,
            velX,
            velY,
            mergeGroup,
            borderRadius,
            backlights,
            ...rest
        } = this.viewModel;
        const p = glassMaterials[variant] || glassMaterials.card;
        const mat = getActiveMaterial(material);
        const blGain = getActiveBacklight();
        const scaledBacklights = (Array.isArray(backlights) && blGain > 0.01)
            ? backlights.map((b) => ({ ...b, opacity: (b.opacity ?? 0.65) * blGain }))
            : null;
        const resolvedTint = tint || (dark ? p.tintDark : p.tintLight);
        const resolvedBlur = Math.max(0.25, Math.min(2.8, (blurLod ?? p.blurLod) * mat.blurMul));
        const resolvedRefract = (refract ?? p.refract) * mat.refractMul;
        const resolvedBevel = Math.max(4, (bevel ?? p.bevel) * mat.bevelMul);
        const resolvedRim = (rim ?? p.rim) * mat.rimMul;
        const resolvedSat = (sat ?? p.sat) * mat.satMul;
        const resolvedRadius = borderRadius !== undefined
            ? borderRadius
            : Math.max(6, Math.round(p.radius * (variant === 'capsule' || variant === 'floating' || variant === 'tabbar' ? mat.pillScale : mat.radiusScale)));
        __v('glass', {
            borderRadius: resolvedRadius,
            squircleN: mat.squircleN,
            glassStyle: 'regular',
            glassTintColor: resolvedTint,
            glassBevel: resolvedBevel,
            glassInnerBevel: p.innerBevel,
            glassRefract: resolvedRefract,
            glassBlurLod: resolvedBlur,
            glassRim: resolvedRim,
            glassSat: resolvedSat,
            glassLift: lift ?? p.lift,
            glassEdr: edr ?? p.edr,
            glassInnerShadow: p.innerShadow,
            glassOuterStroke: p.outerStroke,
            glassNested: nested,
            glassProfileMode: mat.profileMode,
            glassFrostGrain: mat.frostGrain,
            glassZeroDispersion: mat.zeroDispersion,
            glassVelX: mat.allowSquish ? velX : 0,
            glassVelY: mat.allowSquish ? velY : 0,
            mergeGroup: mat.allowMerge ? mergeGroup : 0,
            glassBacklights: scaledBacklights,
            ...rest,
        }, () => {
            __v('slot', {});
        });
    }
}
