#pragma once

#include "include/core/SkPath.h"
#include <algorithm>

enum SkPathOp {
    kDifference_SkPathOp,
    kIntersect_SkPathOp,
    kUnion_SkPathOp,
    kXOR_SkPathOp,
    kReverseDifference_SkPathOp,
};

inline bool Op(const SkPath& one, const SkPath& two, SkPathOp op, SkPath* result) {
    if (!result) return false;
    if (op == kIntersect_SkPathOp) {
        if (one.isEmpty() || two.isEmpty()) {
            // Non-overlapping or empty clip -> keep non-empty verb count with zero-area bounds
            // so CompositionState never mistakes an empty intersection for "unclipped"!
            result->reset();
            result->addRect(SkRect::MakeLTRB(0, 0, 0, 0));
            return true;
        }
        SkRect b1 = one.getBounds();
        SkRect b2 = two.getBounds();
        SkScalar L = std::max(b1.fLeft, b2.fLeft);
        SkScalar T = std::max(b1.fTop, b2.fTop);
        SkScalar R = std::min(b1.fRight, b2.fRight);
        SkScalar B = std::min(b1.fBottom, b2.fBottom);
        result->reset();
        if (L >= R || T >= B) {
            result->addRect(SkRect::MakeLTRB(L, T, L, T));
            return true;
        }
        SkRect inter = SkRect::MakeLTRB(L, T, R, B);
        // Preserve rounded-corner radii on whichever clip corners touch the intersected boundary!
        SkScalar radii[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        bool hasRadius = false;
        auto mergeRadii = [&](const SkPath& p, const SkRect& pb) {
            if (p.simpleShape() == SkPath::SimpleShape::RRect || p.simpleShape() == SkPath::SimpleShape::Oval) {
                const auto& pr = p.simpleRadii();
                if (L <= pb.fLeft + 0.5f && T <= pb.fTop + 0.5f) {
                    radii[0] = std::max(radii[0], pr[0]); radii[1] = std::max(radii[1], pr[1]);
                }
                if (R >= pb.fRight - 0.5f && T <= pb.fTop + 0.5f) {
                    radii[2] = std::max(radii[2], pr[2]); radii[3] = std::max(radii[3], pr[3]);
                }
                if (R >= pb.fRight - 0.5f && B >= pb.fBottom - 0.5f) {
                    radii[4] = std::max(radii[4], pr[4]); radii[5] = std::max(radii[5], pr[5]);
                }
                if (L <= pb.fLeft + 0.5f && B >= pb.fBottom - 0.5f) {
                    radii[6] = std::max(radii[6], pr[6]); radii[7] = std::max(radii[7], pr[7]);
                }
            }
        };
        mergeRadii(one, b1);
        mergeRadii(two, b2);
        for (float rv : radii) if (rv > 0.0f) hasRadius = true;
        if (hasRadius) {
            result->addRoundRect(inter, radii);
        } else {
            result->addRect(inter);
        }
        return true;
    }
    *result = one;
    result->addPath(two);
    return true;
}
