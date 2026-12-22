#pragma once

#include "include/core/SkRefCnt.h"
#include "include/core/SkScalar.h"
#include <vector>

class SkPathEffect : public SkRefCnt {
public:
    enum class Kind { Dash, Path1D };
    SkPathEffect(Kind kind, std::vector<SkScalar> intervals, SkScalar phase)
        : _kind(kind), _intervals(std::move(intervals)), _phase(phase) {}

    Kind kind() const { return _kind; }
    const std::vector<SkScalar>& intervals() const { return _intervals; }
    SkScalar phase() const { return _phase; }

private:
    Kind _kind;
    std::vector<SkScalar> _intervals;
    SkScalar _phase = 0.0f;
};
