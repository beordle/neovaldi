#pragma once

#include "include/core/SkPath.h"
#include "include/core/SkRefCnt.h"
#include <algorithm>
#include <cmath>
#include <vector>

class SkContourMeasure : public SkRefCnt {
public:
    explicit SkContourMeasure(std::vector<SkPoint> poly) : _pts(std::move(poly)) {
        _cumLen.reserve(_pts.size());
        SkScalar acc = 0.0f;
        _cumLen.push_back(0.0f);
        for (size_t i = 1; i < _pts.size(); ++i) {
            acc += (_pts[i] - _pts[i - 1]).length();
            _cumLen.push_back(acc);
        }
        _totalLen = acc;
    }

    SkScalar length() const { return _totalLen; }

    bool getSegment(SkScalar startD, SkScalar stopD, SkPath* dst, bool startWithMoveTo) const {
        if (!dst || _pts.size() < 2 || _totalLen <= 0.0f) return false;
        startD = std::clamp(startD, 0.0f, _totalLen);
        stopD = std::clamp(stopD, 0.0f, _totalLen);
        if (stopD <= startD) return false;

        auto evalAt = [&](SkScalar d, size_t& segIdxOut) -> SkPoint {
            auto it = std::lower_bound(_cumLen.begin(), _cumLen.end(), d);
            if (it == _cumLen.begin()) { segIdxOut = 0; return _pts.front(); }
            if (it == _cumLen.end()) { segIdxOut = _pts.size() - 2; return _pts.back(); }
            size_t idx = static_cast<size_t>(it - _cumLen.begin()) - 1;
            segIdxOut = idx;
            SkScalar l0 = _cumLen[idx], l1 = _cumLen[idx + 1];
            SkScalar t = (l1 > l0) ? (d - l0) / (l1 - l0) : 0.0f;
            return {_pts[idx].fX + (_pts[idx + 1].fX - _pts[idx].fX) * t,
                    _pts[idx].fY + (_pts[idx + 1].fY - _pts[idx].fY) * t};
        };

        size_t s0 = 0, s1 = 0;
        SkPoint pStart = evalAt(startD, s0);
        SkPoint pEnd = evalAt(stopD, s1);
        if (startWithMoveTo) dst->moveTo(pStart);
        else dst->lineTo(pStart);

        for (size_t i = s0 + 1; i <= s1 && i < _pts.size(); ++i) {
            dst->lineTo(_pts[i]);
        }
        dst->lineTo(pEnd);
        return true;
    }

private:
    std::vector<SkPoint> _pts;
    std::vector<SkScalar> _cumLen;
    SkScalar _totalLen = 0.0f;
};

class SkContourMeasureIter {
public:
    SkContourMeasureIter(const SkPath& path, bool forceClosed) {
        SkPath::Iter it(path, forceClosed);
        SkPoint pts[4];
        std::vector<SkPoint> cur;
        auto flush = [&]() {
            if (cur.size() >= 2) {
                auto cm = sk_make_sp<SkContourMeasure>(std::move(cur));
                if (cm->length() > 1e-4f) _contours.push_back(std::move(cm));
            }
            cur.clear();
        };
        for (;;) {
            auto v = it.next(pts);
            if (v == SkPath::kDone_Verb) break;
            switch (v) {
                case SkPath::kMove_Verb:
                    flush();
                    cur.push_back(pts[0]);
                    break;
                case SkPath::kLine_Verb:
                    if (cur.empty()) cur.push_back(pts[0]);
                    cur.push_back(pts[1]);
                    break;
                case SkPath::kQuad_Verb:
                    if (cur.empty()) cur.push_back(pts[0]);
                    for (int k = 1; k <= 8; ++k) {
                        float t = k / 8.0f, mt = 1.0f - t;
                        cur.push_back({mt * mt * pts[0].fX + 2 * mt * t * pts[1].fX + t * t * pts[2].fX,
                                       mt * mt * pts[0].fY + 2 * mt * t * pts[1].fY + t * t * pts[2].fY});
                    }
                    break;
                case SkPath::kConic_Verb: {
                    SkPoint quads[5];
                    SkPath::ConvertConicToQuads(pts[0], pts[1], pts[2], it.conicWeight(), quads, 1);
                    if (cur.empty()) cur.push_back(quads[0]);
                    for (int q = 0; q < 2; ++q) {
                        const SkPoint* qp = &quads[q * 2];
                        for (int k = 1; k <= 6; ++k) {
                            float t = k / 6.0f, mt = 1.0f - t;
                            cur.push_back({mt * mt * qp[0].fX + 2 * mt * t * qp[1].fX + t * t * qp[2].fX,
                                           mt * mt * qp[0].fY + 2 * mt * t * qp[1].fY + t * t * qp[2].fY});
                        }
                    }
                    break;
                }
                case SkPath::kCubic_Verb:
                    if (cur.empty()) cur.push_back(pts[0]);
                    for (int k = 1; k <= 12; ++k) {
                        float t = k / 12.0f, mt = 1.0f - t;
                        cur.push_back({mt * mt * mt * pts[0].fX + 3 * mt * mt * t * pts[1].fX +
                                           3 * mt * t * t * pts[2].fX + t * t * t * pts[3].fX,
                                       mt * mt * mt * pts[0].fY + 3 * mt * mt * t * pts[1].fY +
                                           3 * mt * t * t * pts[2].fY + t * t * t * pts[3].fY});
                    }
                    break;
                case SkPath::kClose_Verb:
                    if (!cur.empty() && cur.back() != cur.front()) cur.push_back(cur.front());
                    flush();
                    break;
                default:
                    break;
            }
        }
        flush();
    }

    sk_sp<SkContourMeasure> next() {
        if (_idx >= _contours.size()) return nullptr;
        return _contours[_idx++];
    }

private:
    std::vector<sk_sp<SkContourMeasure>> _contours;
    size_t _idx = 0;
};
