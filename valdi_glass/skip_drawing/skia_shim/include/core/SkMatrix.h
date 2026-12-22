#pragma once

#include "include/core/SkRect.h"
#include <algorithm>
#include <cmath>

class SkMatrix {
public:
    static constexpr int kMScaleX = 0;
    static constexpr int kMSkewX  = 1;
    static constexpr int kMTransX = 2;
    static constexpr int kMSkewY  = 3;
    static constexpr int kMScaleY = 4;
    static constexpr int kMTransY = 5;
    static constexpr int kMPersp0 = 6;
    static constexpr int kMPersp1 = 7;
    static constexpr int kMPersp2 = 8;

    static constexpr int kAScaleX = 0;
    static constexpr int kASkewY  = 1;
    static constexpr int kASkewX  = 2;
    static constexpr int kAScaleY = 3;
    static constexpr int kATransX = 4;
    static constexpr int kATransY = 5;

    SkMatrix() { setIdentity(); }

    static SkMatrix I() { return SkMatrix(); }
    static SkMatrix Scale(SkScalar sx, SkScalar sy) {
        SkMatrix m; m.setScale(sx, sy); return m;
    }
    static SkMatrix Translate(SkScalar dx, SkScalar dy) {
        SkMatrix m; m.setTranslate(dx, dy); return m;
    }

    void setIdentity() {
        fMat[0] = 1; fMat[1] = 0; fMat[2] = 0;
        fMat[3] = 0; fMat[4] = 1; fMat[5] = 0;
        fMat[6] = 0; fMat[7] = 0; fMat[8] = 1;
    }
    void reset() { setIdentity(); }

    SkScalar get(int i) const { return fMat[i]; }
    SkScalar operator[](int i) const { return fMat[i]; }
    void set(int i, SkScalar v) { fMat[i] = v; }

    SkScalar getScaleX() const { return fMat[kMScaleX]; }
    SkScalar getScaleY() const { return fMat[kMScaleY]; }
    SkScalar getSkewY() const { return fMat[kMSkewY]; }
    SkScalar getSkewX() const { return fMat[kMSkewX]; }
    SkScalar getTranslateX() const { return fMat[kMTransX]; }
    SkScalar getTranslateY() const { return fMat[kMTransY]; }
    SkScalar getPerspX() const { return fMat[kMPersp0]; }
    SkScalar getPerspY() const { return fMat[kMPersp1]; }

    void setScaleX(SkScalar v) { fMat[kMScaleX] = v; }
    void setScaleY(SkScalar v) { fMat[kMScaleY] = v; }
    void setSkewX(SkScalar v) { fMat[kMSkewX] = v; }
    void setSkewY(SkScalar v) { fMat[kMSkewY] = v; }
    void setTranslateX(SkScalar v) { fMat[kMTransX] = v; }
    void setTranslateY(SkScalar v) { fMat[kMTransY] = v; }

    void setTranslate(SkScalar dx, SkScalar dy) {
        setIdentity();
        fMat[kMTransX] = dx;
        fMat[kMTransY] = dy;
    }
    void setScale(SkScalar sx, SkScalar sy, SkScalar px = 0, SkScalar py = 0) {
        setIdentity();
        fMat[kMScaleX] = sx;
        fMat[kMScaleY] = sy;
        fMat[kMTransX] = px - sx * px;
        fMat[kMTransY] = py - sy * py;
    }
    void setScaleTranslate(SkScalar sx, SkScalar sy, SkScalar tx, SkScalar ty) {
        setIdentity();
        fMat[kMScaleX] = sx;
        fMat[kMScaleY] = sy;
        fMat[kMTransX] = tx;
        fMat[kMTransY] = ty;
    }
    void setRotate(SkScalar degrees, SkScalar px = 0, SkScalar py = 0) {
        SkScalar rad = SkDegreesToRadians(degrees);
        SkScalar s = std::sin(rad);
        SkScalar c = std::cos(rad);
        fMat[0] = c;  fMat[1] = -s; fMat[2] = s * py + (1.0f - c) * px;
        fMat[3] = s;  fMat[4] = c;  fMat[5] = -s * px + (1.0f - c) * py;
        fMat[6] = 0;  fMat[7] = 0;  fMat[8] = 1;
    }
    void setAll(SkScalar sx, SkScalar kx, SkScalar tx,
                SkScalar ky, SkScalar sy, SkScalar ty,
                SkScalar p0, SkScalar p1, SkScalar p2) {
        fMat[0] = sx; fMat[1] = kx; fMat[2] = tx;
        fMat[3] = ky; fMat[4] = sy; fMat[5] = ty;
        fMat[6] = p0; fMat[7] = p1; fMat[8] = p2;
    }
    void set9(const SkScalar b[9]) {
        for (int i = 0; i < 9; ++i) fMat[i] = b[i];
    }
    void get9(SkScalar b[9]) const {
        for (int i = 0; i < 9; ++i) b[i] = fMat[i];
    }

    static SkMatrix Concat(const SkMatrix& a, const SkMatrix& b) {
        SkMatrix r;
        for (int row = 0; row < 3; ++row) {
            for (int col = 0; col < 3; ++col) {
                r.fMat[row * 3 + col] =
                    a.fMat[row * 3 + 0] * b.fMat[0 * 3 + col] +
                    a.fMat[row * 3 + 1] * b.fMat[1 * 3 + col] +
                    a.fMat[row * 3 + 2] * b.fMat[2 * 3 + col];
            }
        }
        return r;
    }

    void setConcat(const SkMatrix& a, const SkMatrix& b) { *this = Concat(a, b); }
    void preConcat(const SkMatrix& other) { *this = Concat(*this, other); }
    void postConcat(const SkMatrix& other) { *this = Concat(other, *this); }

    void preTranslate(SkScalar dx, SkScalar dy) {
        SkMatrix t; t.setTranslate(dx, dy); preConcat(t);
    }
    void postTranslate(SkScalar dx, SkScalar dy) {
        SkMatrix t; t.setTranslate(dx, dy); postConcat(t);
    }
    void preScale(SkScalar sx, SkScalar sy, SkScalar px = 0, SkScalar py = 0) {
        SkMatrix s; s.setScale(sx, sy, px, py); preConcat(s);
    }
    void postScale(SkScalar sx, SkScalar sy, SkScalar px = 0, SkScalar py = 0) {
        SkMatrix s; s.setScale(sx, sy, px, py); postConcat(s);
    }
    void preRotate(SkScalar degrees, SkScalar px = 0, SkScalar py = 0) {
        SkMatrix r; r.setRotate(degrees, px, py); preConcat(r);
    }
    void postRotate(SkScalar degrees, SkScalar px = 0, SkScalar py = 0) {
        SkMatrix r; r.setRotate(degrees, px, py); postConcat(r);
    }

    bool hasPerspective() const {
        return fMat[6] != 0.0f || fMat[7] != 0.0f || fMat[8] != 1.0f;
    }
    bool isIdentity() const {
        return fMat[0] == 1.0f && fMat[1] == 0.0f && fMat[2] == 0.0f &&
               fMat[3] == 0.0f && fMat[4] == 1.0f && fMat[5] == 0.0f &&
               !hasPerspective();
    }
    bool isTranslate() const {
        return fMat[0] == 1.0f && fMat[1] == 0.0f &&
               fMat[3] == 0.0f && fMat[4] == 1.0f && !hasPerspective();
    }
    bool isScaleTranslate() const {
        return fMat[1] == 0.0f && fMat[3] == 0.0f && !hasPerspective();
    }

    bool asAffine(SkScalar affine[6]) const {
        if (hasPerspective()) return false;
        if (affine) {
            affine[kAScaleX] = fMat[kMScaleX];
            affine[kASkewY]  = fMat[kMSkewY];
            affine[kASkewX]  = fMat[kMSkewX];
            affine[kAScaleY] = fMat[kMScaleY];
            affine[kATransX] = fMat[kMTransX];
            affine[kATransY] = fMat[kMTransY];
        }
        return true;
    }

    SkPoint mapXY(SkScalar x, SkScalar y) const {
        SkScalar nx = fMat[0] * x + fMat[1] * y + fMat[2];
        SkScalar ny = fMat[3] * x + fMat[4] * y + fMat[5];
        if (hasPerspective()) {
            SkScalar w = fMat[6] * x + fMat[7] * y + fMat[8];
            if (w != 0.0f) { nx /= w; ny /= w; }
        }
        return {nx, ny};
    }

    void mapXY(SkScalar x, SkScalar y, SkPoint* result) const {
        if (result) *result = mapXY(x, y);
    }

    void mapPoints(SkPoint dst[], const SkPoint src[], int count) const {
        for (int i = 0; i < count; ++i) {
            dst[i] = mapXY(src[i].fX, src[i].fY);
        }
    }

    void mapPoints(SkPoint pts[], int count) const {
        mapPoints(pts, pts, count);
    }

    SkRect mapRect(const SkRect& src) const {
        if (src.isEmpty()) return SkRect::MakeEmpty();
        if (isScaleTranslate() && fMat[0] >= 0.0f && fMat[4] >= 0.0f) {
            return SkRect::MakeLTRB(
                src.fLeft * fMat[0] + fMat[2],
                src.fTop * fMat[4] + fMat[5],
                src.fRight * fMat[0] + fMat[2],
                src.fBottom * fMat[4] + fMat[5]);
        }
        SkPoint q[4] = {
            mapXY(src.fLeft, src.fTop),
            mapXY(src.fRight, src.fTop),
            mapXY(src.fRight, src.fBottom),
            mapXY(src.fLeft, src.fBottom),
        };
        SkScalar l = q[0].fX, r = q[0].fX, t = q[0].fY, b = q[0].fY;
        for (int i = 1; i < 4; ++i) {
            l = std::min(l, q[i].fX); r = std::max(r, q[i].fX);
            t = std::min(t, q[i].fY); b = std::max(b, q[i].fY);
        }
        return SkRect::MakeLTRB(l, t, r, b);
    }
    bool mapRect(SkRect* dst, const SkRect& src) const {
        if (dst) *dst = mapRect(src);
        return isScaleTranslate();
    }

    bool invert(SkMatrix* inv) const {
        double a = fMat[0], b = fMat[1], c = fMat[2];
        double d = fMat[3], e = fMat[4], f = fMat[5];
        double g = fMat[6], h = fMat[7], k = fMat[8];
        double A = e * k - f * h;
        double B = -(d * k - f * g);
        double C = d * h - e * g;
        double det = a * A + b * B + c * C;
        if (std::fabs(det) < 1e-12) return false;
        if (inv) {
            double invDet = 1.0 / det;
            inv->fMat[0] = static_cast<float>(A * invDet);
            inv->fMat[1] = static_cast<float>(-(b * k - c * h) * invDet);
            inv->fMat[2] = static_cast<float>((b * f - c * e) * invDet);
            inv->fMat[3] = static_cast<float>(B * invDet);
            inv->fMat[4] = static_cast<float>((a * k - c * g) * invDet);
            inv->fMat[5] = static_cast<float>(-(a * f - c * d) * invDet);
            inv->fMat[6] = static_cast<float>(C * invDet);
            inv->fMat[7] = static_cast<float>(-(a * h - b * g) * invDet);
            inv->fMat[8] = static_cast<float>((a * e - b * d) * invDet);
        }
        return true;
    }

    bool operator==(const SkMatrix& o) const {
        for (int i = 0; i < 9; ++i) if (fMat[i] != o.fMat[i]) return false;
        return true;
    }
    bool operator!=(const SkMatrix& o) const { return !(*this == o); }

private:
    SkScalar fMat[9];
};
