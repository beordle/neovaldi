#pragma once

#include "include/core/SkMatrix.h"
#include "include/core/SkPoint.h"
#include "include/core/SkRect.h"
#include "include/core/SkStream.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

enum class SkPathDirection {
    kCW,
    kCCW,
};

enum class SkPathFillType {
    kWinding,
    kEvenOdd,
    kInverseWinding,
    kInverseEvenOdd,
};

class SkPath {
public:
    enum Verb {
        kMove_Verb = 0,
        kLine_Verb = 1,
        kQuad_Verb = 2,
        kConic_Verb = 3,
        kCubic_Verb = 4,
        kClose_Verb = 5,
        kDone_Verb = 6,
    };

    enum class SimpleShape : uint8_t {
        None = 0,
        Rect = 1,
        RRect = 2,
        Oval = 3,
    };

    SkPath() = default;

    bool isEmpty() const { return _verbs.empty(); }

    void reset() {
        _verbs.clear();
        _pts.clear();
        _conicWeights.clear();
        _simpleShape = SimpleShape::None;
        _simpleRect = SkRect::MakeEmpty();
        _simpleRadii.fill(0.0f);
        _boundsDirty = true;
    }

    SkPathFillType getFillType() const { return _fillType; }
    void setFillType(SkPathFillType ft) { _fillType = ft; }

    SimpleShape simpleShape() const { return _simpleShape; }
    const SkRect& simpleRect() const { return _simpleRect; }
    const std::array<SkScalar, 8>& simpleRadii() const { return _simpleRadii; }

    void moveTo(SkScalar x, SkScalar y) {
        _simpleShape = SimpleShape::None;
        _verbs.push_back(kMove_Verb);
        _pts.push_back({x, y});
        _boundsDirty = true;
    }
    void moveTo(const SkPoint& p) { moveTo(p.fX, p.fY); }

    void lineTo(SkScalar x, SkScalar y) {
        if (_verbs.empty()) moveTo(0, 0);
        _simpleShape = SimpleShape::None;
        _verbs.push_back(kLine_Verb);
        _pts.push_back({x, y});
        _boundsDirty = true;
    }
    void lineTo(const SkPoint& p) { lineTo(p.fX, p.fY); }

    void quadTo(SkScalar x1, SkScalar y1, SkScalar x2, SkScalar y2) {
        if (_verbs.empty()) moveTo(0, 0);
        _simpleShape = SimpleShape::None;
        _verbs.push_back(kQuad_Verb);
        _pts.push_back({x1, y1});
        _pts.push_back({x2, y2});
        _boundsDirty = true;
    }
    void quadTo(const SkPoint& p1, const SkPoint& p2) { quadTo(p1.fX, p1.fY, p2.fX, p2.fY); }

    void conicTo(SkScalar x1, SkScalar y1, SkScalar x2, SkScalar y2, SkScalar w) {
        if (_verbs.empty()) moveTo(0, 0);
        _simpleShape = SimpleShape::None;
        _verbs.push_back(kConic_Verb);
        _pts.push_back({x1, y1});
        _pts.push_back({x2, y2});
        _conicWeights.push_back(w);
        _boundsDirty = true;
    }

    void cubicTo(SkScalar x1, SkScalar y1, SkScalar x2, SkScalar y2, SkScalar x3, SkScalar y3) {
        if (_verbs.empty()) moveTo(0, 0);
        _simpleShape = SimpleShape::None;
        _verbs.push_back(kCubic_Verb);
        _pts.push_back({x1, y1});
        _pts.push_back({x2, y2});
        _pts.push_back({x3, y3});
        _boundsDirty = true;
    }

    void close() {
        if (!_verbs.empty() && _verbs.back() != kClose_Verb) {
            _verbs.push_back(kClose_Verb);
        }
    }

    void addRect(const SkRect& rect, SkPathDirection dir = SkPathDirection::kCW) {
        bool wasEmpty = _verbs.empty();
        _verbs.push_back(kMove_Verb); _pts.push_back({rect.fLeft, rect.fTop});
        if (dir == SkPathDirection::kCW) {
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fRight, rect.fTop});
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fRight, rect.fBottom});
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fLeft, rect.fBottom});
        } else {
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fLeft, rect.fBottom});
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fRight, rect.fBottom});
            _verbs.push_back(kLine_Verb); _pts.push_back({rect.fRight, rect.fTop});
        }
        _verbs.push_back(kClose_Verb);
        if (wasEmpty) {
            _simpleShape = SimpleShape::Rect;
            _simpleRect = rect;
            _simpleRadii.fill(0.0f);
        } else {
            _simpleShape = SimpleShape::None;
        }
        _boundsDirty = true;
    }

    void addRoundRect(const SkRect& bounds, const SkScalar radii[8], SkPathDirection dir = SkPathDirection::kCW) {
        bool wasEmpty = _verbs.empty();
        // Record smooth cubic approximation for general iterators AND keep exact analytical RRect tag for GPU SDF!
        constexpr SkScalar kKappa = 0.55228475f;
        SkScalar tlx = std::min(radii[0], bounds.width() * 0.5f), tly = std::min(radii[1], bounds.height() * 0.5f);
        SkScalar trx = std::min(radii[2], bounds.width() * 0.5f), try_ = std::min(radii[3], bounds.height() * 0.5f);
        SkScalar brx = std::min(radii[4], bounds.width() * 0.5f), bry = std::min(radii[5], bounds.height() * 0.5f);
        SkScalar blx = std::min(radii[6], bounds.width() * 0.5f), bly = std::min(radii[7], bounds.height() * 0.5f);

        moveTo(bounds.fLeft + tlx, bounds.fTop);
        lineTo(bounds.fRight - trx, bounds.fTop);
        if (trx > 0 || try_ > 0)
            cubicTo(bounds.fRight - trx * (1 - kKappa), bounds.fTop,
                    bounds.fRight, bounds.fTop + try_ * (1 - kKappa),
                    bounds.fRight, bounds.fTop + try_);
        lineTo(bounds.fRight, bounds.fBottom - bry);
        if (brx > 0 || bry > 0)
            cubicTo(bounds.fRight, bounds.fBottom - bry * (1 - kKappa),
                    bounds.fRight - brx * (1 - kKappa), bounds.fBottom,
                    bounds.fRight - brx, bounds.fBottom);
        lineTo(bounds.fLeft + blx, bounds.fBottom);
        if (blx > 0 || bly > 0)
            cubicTo(bounds.fLeft + blx * (1 - kKappa), bounds.fBottom,
                    bounds.fLeft, bounds.fBottom - bly * (1 - kKappa),
                    bounds.fLeft, bounds.fBottom - bly);
        lineTo(bounds.fLeft, bounds.fTop + tly);
        if (tlx > 0 || tly > 0)
            cubicTo(bounds.fLeft, bounds.fTop + tly * (1 - kKappa),
                    bounds.fLeft + tlx * (1 - kKappa), bounds.fTop,
                    bounds.fLeft + tlx, bounds.fTop);
        close();
        (void)dir;
        if (wasEmpty) {
            _simpleShape = SimpleShape::RRect;
            _simpleRect = bounds;
            for (int i = 0; i < 8; ++i) _simpleRadii[i] = radii[i];
        } else {
            _simpleShape = SimpleShape::None;
        }
        _boundsDirty = true;
    }

    void addRoundRect(const SkRect& bounds, SkScalar rx, SkScalar ry, SkPathDirection dir = SkPathDirection::kCW) {
        SkScalar r[8] = {rx, ry, rx, ry, rx, ry, rx, ry};
        addRoundRect(bounds, r, dir);
    }

    void addOval(const SkRect& bounds, SkPathDirection dir = SkPathDirection::kCW) {
        bool wasEmpty = _verbs.empty();
        SkScalar rx = bounds.width() * 0.5f;
        SkScalar ry = bounds.height() * 0.5f;
        addRoundRect(bounds, rx, ry, dir);
        if (wasEmpty) {
            _simpleShape = SimpleShape::Oval;
            _simpleRect = bounds;
            _simpleRadii = {rx, ry, rx, ry, rx, ry, rx, ry};
        }
    }

    void addCircle(SkScalar x, SkScalar y, SkScalar radius, SkPathDirection dir = SkPathDirection::kCW) {
        addOval(SkRect::MakeLTRB(x - radius, y - radius, x + radius, y + radius), dir);
    }

    void addArc(const SkRect& oval, SkScalar startAngleDeg, SkScalar sweepAngleDeg) {
        if (oval.isEmpty() || sweepAngleDeg == 0.0f) return;
        _simpleShape = SimpleShape::None;
        SkScalar cx = oval.centerX(), cy = oval.centerY();
        SkScalar rx = oval.width() * 0.5f, ry = oval.height() * 0.5f;
        int segs = std::max(1, static_cast<int>(std::ceil(std::fabs(sweepAngleDeg) / 45.0f)));
        SkScalar stepDeg = sweepAngleDeg / static_cast<SkScalar>(segs);
        SkScalar a0 = SkDegreesToRadians(startAngleDeg);
        moveTo(cx + rx * std::cos(a0), cy + ry * std::sin(a0));
        for (int i = 0; i < segs; ++i) {
            SkScalar th0 = SkDegreesToRadians(startAngleDeg + stepDeg * i);
            SkScalar th1 = SkDegreesToRadians(startAngleDeg + stepDeg * (i + 1));
            SkScalar dth = th1 - th0;
            SkScalar alpha = (4.0f / 3.0f) * std::tan(dth * 0.25f);
            SkScalar c0 = std::cos(th0), s0 = std::sin(th0);
            SkScalar c1 = std::cos(th1), s1 = std::sin(th1);
            cubicTo(cx + rx * (c0 - alpha * s0), cy + ry * (s0 + alpha * c0),
                    cx + rx * (c1 + alpha * s1), cy + ry * (s1 - alpha * c1),
                    cx + rx * c1, cy + ry * s1);
        }
        _boundsDirty = true;
    }

    void addPath(const SkPath& other) {
        if (other.isEmpty()) return;
        _simpleShape = SimpleShape::None;
        _verbs.insert(_verbs.end(), other._verbs.begin(), other._verbs.end());
        _pts.insert(_pts.end(), other._pts.begin(), other._pts.end());
        _conicWeights.insert(_conicWeights.end(), other._conicWeights.begin(), other._conicWeights.end());
        _boundsDirty = true;
    }

    void transform(const SkMatrix& matrix) {
        if (!matrix.isIdentity()) {
            matrix.mapPoints(_pts.data(), static_cast<int>(_pts.size()));
            if (_simpleShape != SimpleShape::None && matrix.isScaleTranslate() &&
                matrix.getScaleX() > 0 && matrix.getScaleY() > 0) {
                _simpleRect = matrix.mapRect(_simpleRect);
                for (int i = 0; i < 8; i += 2) {
                    _simpleRadii[i] *= matrix.getScaleX();
                    _simpleRadii[i + 1] *= matrix.getScaleY();
                }
            } else {
                _simpleShape = SimpleShape::None;
            }
            _boundsDirty = true;
        }
    }

    const SkRect& getBounds() const {
        if (_boundsDirty) {
            if (_pts.empty()) {
                _cachedBounds = SkRect::MakeEmpty();
            } else {
                SkScalar l = _pts[0].fX, r = _pts[0].fX;
                SkScalar t = _pts[0].fY, b = _pts[0].fY;
                for (size_t i = 1; i < _pts.size(); ++i) {
                    l = std::min(l, _pts[i].fX); r = std::max(r, _pts[i].fX);
                    t = std::min(t, _pts[i].fY); b = std::max(b, _pts[i].fY);
                }
                _cachedBounds = SkRect::MakeLTRB(l, t, r, b);
            }
            _boundsDirty = false;
        }
        return _cachedBounds;
    }

    void dump(SkWStream* stream, bool /*dumpAsHex*/) const {
        if (stream) stream->writeText("SkipPath");
    }

    static int ConvertConicToQuads(const SkPoint& p0,
                                   const SkPoint& p1,
                                   const SkPoint& p2,
                                   SkScalar w,
                                   SkPoint pts[],
                                   int pow2) {
        (void)pow2;
        // 2-quad rational conic split at t = 0.5
        SkScalar inv = 1.0f / (1.0f + w);
        SkPoint c0 = {(p0.fX + w * p1.fX) * inv, (p0.fY + w * p1.fY) * inv};
        SkPoint c1 = {(p2.fX + w * p1.fX) * inv, (p2.fY + w * p1.fY) * inv};
        SkPoint mid = {0.5f * (c0.fX + c1.fX), 0.5f * (c0.fY + c1.fY)};
        pts[0] = p0;
        pts[1] = c0;
        pts[2] = mid;
        pts[3] = c1;
        pts[4] = p2;
        return 2;
    }

    class Iter {
    public:
        Iter(const SkPath& path, bool forceClose)
            : _path(&path), _forceClose(forceClose) {}

        Verb next(SkPoint pts[4]) {
            if (_verbIdx >= _path->_verbs.size()) {
                if (_forceClose && _needClose) {
                    _needClose = false;
                    pts[0] = _lastPt;
                    pts[1] = _movePt;
                    return kClose_Verb;
                }
                return kDone_Verb;
            }
            Verb v = static_cast<Verb>(_path->_verbs[_verbIdx++]);
            switch (v) {
                case kMove_Verb:
                    pts[0] = _path->_pts[_ptIdx++];
                    _movePt = _lastPt = pts[0];
                    _needClose = true;
                    return kMove_Verb;
                case kLine_Verb:
                    pts[0] = _lastPt;
                    pts[1] = _path->_pts[_ptIdx++];
                    _lastPt = pts[1];
                    return kLine_Verb;
                case kQuad_Verb:
                    pts[0] = _lastPt;
                    pts[1] = _path->_pts[_ptIdx++];
                    pts[2] = _path->_pts[_ptIdx++];
                    _lastPt = pts[2];
                    return kQuad_Verb;
                case kConic_Verb:
                    pts[0] = _lastPt;
                    pts[1] = _path->_pts[_ptIdx++];
                    pts[2] = _path->_pts[_ptIdx++];
                    _lastConicW = _path->_conicWeights[_conicIdx++];
                    _lastPt = pts[2];
                    return kConic_Verb;
                case kCubic_Verb:
                    pts[0] = _lastPt;
                    pts[1] = _path->_pts[_ptIdx++];
                    pts[2] = _path->_pts[_ptIdx++];
                    pts[3] = _path->_pts[_ptIdx++];
                    _lastPt = pts[3];
                    return kCubic_Verb;
                case kClose_Verb:
                    pts[0] = _lastPt;
                    pts[1] = _movePt;
                    _lastPt = _movePt;
                    _needClose = false;
                    return kClose_Verb;
                default:
                    return kDone_Verb;
            }
        }

        SkScalar conicWeight() const { return _lastConicW; }

    private:
        const SkPath* _path;
        size_t _verbIdx = 0;
        size_t _ptIdx = 0;
        size_t _conicIdx = 0;
        SkPoint _movePt{};
        SkPoint _lastPt{};
        SkScalar _lastConicW = 1.0f;
        bool _forceClose = false;
        bool _needClose = false;
    };

    bool operator==(const SkPath& o) const {
        return _fillType == o._fillType && _verbs == o._verbs && _pts == o._pts && _conicWeights == o._conicWeights;
    }
    bool operator!=(const SkPath& o) const { return !(*this == o); }

private:
    std::vector<uint8_t> _verbs;
    std::vector<SkPoint> _pts;
    std::vector<SkScalar> _conicWeights;
    SkPathFillType _fillType = SkPathFillType::kWinding;
    SimpleShape _simpleShape = SimpleShape::None;
    SkRect _simpleRect = SkRect::MakeEmpty();
    std::array<SkScalar, 8> _simpleRadii{};
    mutable SkRect _cachedBounds = SkRect::MakeEmpty();
    mutable bool _boundsDirty = true;
};
